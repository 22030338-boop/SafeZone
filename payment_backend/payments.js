const express = require('express');
const { MercadoPagoConfig, Preference } = require('mercadopago');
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
      planId,
      planName: plan.name,
      amount: plan.price,
      currency: 'MXN',
      status: 'pending',
      paymentProvider: 'mercadopago',
      preferenceId: preference.id,
      createdAt: new Date(),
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

module.exports = router;
