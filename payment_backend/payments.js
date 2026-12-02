const express = require('express');
const {
  MercadoPagoConfig,
  Preference,
  Payment,
  WebhookSignatureValidator,
} = require('mercadopago');

const { FieldValue } = require('firebase-admin/firestore');
const { auth, db } = require('./firebase');

const router = express.Router();

const plans = {
  plus: {
    name: 'Protección Plus',
    price: 49,
  },
  premium: {
    name: 'Protección Premium',
    price: 99,
  },
};

const client = new MercadoPagoConfig({
  accessToken: process.env.MP_ACCESS_TOKEN,
});

const preferenceClient = new Preference(client);
const paymentClient = new Payment(client);

// Verifica que la solicitud venga de un usuario autenticado en Firebase.
async function verificarUsuario(req, res, next) {
  try {
    const authorization = req.headers.authorization || '';
    const token = authorization.startsWith('Bearer ')
      ? authorization.substring(7)
      : null;

    if (!token) {
      return res.status(401).json({
        error: 'Falta el token de autenticación.',
      });
    }

    req.user = await auth.verifyIdToken(token);
    next();
  } catch (error) {
    return res.status(401).json({
      error: 'Token de autenticación inválido.',
    });
  }
}

// Crear preferencia de pago.
router.post('/create-preference', verificarUsuario, async (req, res) => {
  try {
    const { planId } = req.body;
    const plan = plans[planId];

    if (!plan) {
      return res.status(400).json({
        error: 'El plan seleccionado no es válido.',
      });
    }

    if (!process.env.MP_ACCESS_TOKEN) {
      return res.status(500).json({
        error: 'Mercado Pago no está configurado.',
      });
    }

    const paymentRef = db.collection('payments').doc();

    const preference = await preferenceClient.create({
      body: {
        notification_url: 'https://safezone-payment-backend.onrender.com/api/payments/webhook', 
        items: [
          {
            id: planId,
            title: plan.name,
            quantity: 1,
            currency_id: 'MXN',
            unit_price: plan.price,
          },
        ],
        external_reference: paymentRef.id,
        metadata: {
          userId: req.user.uid,
          planId,
          paymentDocumentId: paymentRef.id,
        },
      },
    });

    await paymentRef.set({
      userId: req.user.uid,
      userEmail: req.user.email || null,
      planId,
      planName: plan.name,
      amount: plan.price,
      currency: 'MXN',
      status: 'pending',
      paymentProvider: 'mercadopago',
      preferenceId: preference.id,
      createdAt: FieldValue.serverTimestamp(),
    });

    res.json({
      paymentId: paymentRef.id,
      preferenceId: preference.id,
      checkoutUrl: preference.sandbox_init_point || preference.init_point,
    });
  } catch (error) {
    console.error('Error creando preferencia:', error.message);

    res.status(500).json({
      error: 'No fue posible iniciar el pago.',
    });
  }
});

// Webhook de Mercado Pago.
router.post('/webhook', async (req, res) => {
  try {
    const secret = process.env.MP_WEBHOOK_SECRET;

    if (!secret) {
      console.error('Falta configurar MP_WEBHOOK_SECRET.');
      return res.status(500).send('Webhook no configurado.');
    }

    if (!process.env.MP_ACCESS_TOKEN) {
      return res.status(500).send('Mercado Pago no configurado.');
    }

    const dataId = req.query['data.id'];

    if (typeof dataId !== 'string' || !dataId) {
      return res.status(400).send('Falta el ID del pago.');
    }

    // Validar firma de Mercado Pago.
    try {
      WebhookSignatureValidator.validate({
        xSignature: req.headers['x-signature'],
        xRequestId: req.headers['x-request-id'],
        dataId,
        secret,
        toleranceSeconds: 300,
      });
    } catch (error) {
      console.warn('Firma de webhook inválida.');
      return res.status(401).send('Firma inválida.');
    }

    // Ignorar notificaciones que no correspondan a pagos.
    const notificationType =
      req.query.type || req.body?.type;

    if (notificationType && notificationType !== 'payment') {
      return res.sendStatus(200);
    }

    // Consultar directamente el pago en Mercado Pago.
    const payment = await paymentClient.get({
      id: dataId,
    });

    const externalReference = payment.external_reference;

    if (!externalReference) {
      return res.sendStatus(200);
    }

    const paymentRef = db
      .collection('payments')
      .doc(String(externalReference));

    const paymentSnapshot = await paymentRef.get();

    if (!paymentSnapshot.exists) {
      console.warn('Pago sin documento asociado en Firestore.');
      return res.sendStatus(200);
    }

    const localPayment = paymentSnapshot.data();
    const plan = plans[localPayment.planId];

    // Comprobar que el pago corresponde a nuestra compra.
    if (
      !plan ||
      String(payment.id) !== String(dataId) ||
      payment.external_reference !== paymentRef.id ||
      Number(payment.transaction_amount) !== Number(localPayment.amount) ||
      payment.currency_id !== 'MXN' ||
      Number(localPayment.amount) !== plan.price ||
      localPayment.currency !== 'MXN'
    ) {
      console.error('Los datos del pago no coinciden con Firestore.');
      return res.status(400).send('Datos del pago no válidos.');
    }

    // Los pagos no aprobados nunca activan suscripciones.
    if (payment.status !== 'approved') {
      await db.runTransaction(async (transaction) => {
        const currentSnapshot = await transaction.get(paymentRef);

        if (!currentSnapshot.exists) return;

        const currentPayment = currentSnapshot.data();

        // Nunca degradar un pago que ya fue aprobado.
        if (currentPayment.status === 'approved') return;

        transaction.update(paymentRef, {
          status: payment.status || 'pending',
          mpPaymentId: String(payment.id),
          mpPaymentStatus: payment.status || 'unknown',
          updatedAt: FieldValue.serverTimestamp(),
        });
      });

      return res.sendStatus(200);
    }

    // Activación atómica e idempotente.
    const subscriptionRef = db
      .collection('subscriptions')
      .doc(paymentRef.id);

    await db.runTransaction(async (transaction) => {
      const currentPaymentSnapshot = await transaction.get(paymentRef);
      const existingSubscriptionSnapshot =
        await transaction.get(subscriptionRef);

      if (!currentPaymentSnapshot.exists) {
        throw new Error('El registro del pago ya no existe.');
      }

      const currentPayment = currentPaymentSnapshot.data();

      // Evitar procesar dos veces el mismo pago.
      if (
        currentPayment.status === 'approved' ||
        existingSubscriptionSnapshot.exists
      ) {
        return;
      }

      // Consultar suscripciones activas del usuario.
      const activeSubscriptionsQuery = db
        .collection('subscriptions')
        .where('userId', '==', currentPayment.userId)
        .where('status', '==', 'active');

      const activeSubscriptionsSnapshot =
        await transaction.get(activeSubscriptionsQuery);

      // Reemplazar las suscripciones anteriores.
      for (const document of activeSubscriptionsSnapshot.docs) {
        transaction.update(document.ref, {
          status: 'replaced',
          updatedAt: FieldValue.serverTimestamp(),
        });
      }

      // Crear la nueva suscripción.
      transaction.set(subscriptionRef, {
        userId: currentPayment.userId,
        userEmail: currentPayment.userEmail || null,
        planId: currentPayment.planId,
        planName: currentPayment.planName,
        price: currentPayment.amount,
        currency: 'MXN',
        billingPeriod: 'monthly',
        status: 'active',
        paymentStatus: 'approved',
        paymentMethod: 'mercadopago',
        paymentId: String(payment.id),
        paymentDocumentId: paymentRef.id,
        createdAt: FieldValue.serverTimestamp(),
      });

      // Marcar el pago como aprobado.
      transaction.update(paymentRef, {
        status: 'approved',
        mpPaymentId: String(payment.id),
        mpPaymentStatus: 'approved',
        subscriptionId: subscriptionRef.id,
        approvedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });

    console.log(`Pago ${payment.id} procesado correctamente.`);

    return res.sendStatus(200);
  } catch (error) {
    console.error('Error procesando webhook:', error.message);

    return res.status(500).send('Error procesando el pago.');
  }
});

module.exports = router;

