import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class SubscriptionService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  static const String _backendUrl =
      'https://safezone-payment-backend.onrender.com';

  // Registrar directamente el plan gratuito.
  Future<String> crearSuscripcion({
    required String planId,
    required String planName,
    required int price,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Debes iniciar sesión para continuar.');
    }

    if (planId != 'free' || price != 0) {
      throw Exception(
        'Los planes de pago deben procesarse mediante Mercado Pago.',
      );
    }

    final subscriptionsRef = _firestore.collection('subscriptions');
    final newSubscriptionRef = subscriptionsRef.doc();

    final previousSubscriptions = await subscriptionsRef
        .where('userId', isEqualTo: user.uid)
        .get();

    await _firestore.runTransaction((transaction) async {
      for (final document in previousSubscriptions.docs) {
        final data = document.data();

        if (data['status'] == 'active') {
          transaction.update(document.reference, {
            'status': 'replaced',
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }

      transaction.set(newSubscriptionRef, {
        'userId': user.uid,
        'userEmail': user.email,
        'planId': 'free',
        'planName': 'Gratuito',
        'price': 0,
        'currency': 'MXN',
        'billingPeriod': 'free',
        'status': 'active',
        'paymentStatus': 'not_required',
        'paymentMethod': 'academic_simulation',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });

    return newSubscriptionRef.id;
  }

  // Crear preferencia de pago en Mercado Pago.
  Future<({String paymentId, String checkoutUrl})> crearPreferenciaPago({
    required String planId,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Debes iniciar sesión para continuar.');
    }

    if (planId != 'plus' && planId != 'premium') {
      throw Exception('El plan seleccionado no es válido.');
    }

    final idToken = await user.getIdToken();

    if (idToken == null || idToken.isEmpty) {
      throw Exception('No se pudo obtener el token de autenticación.');
    }

    final response = await http.post(
      Uri.parse('$_backendUrl/api/payments/create-preference'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
      body: jsonEncode({
        'planId': planId,
      }),
    ).timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      String message = 'No se pudo iniciar el pago.';

      try {
        final data = jsonDecode(response.body);

        if (data is Map && data['error'] is String) {
          message = data['error'];
        }
      } catch (_) {
        // Conservar el mensaje genérico si la respuesta no es JSON.
      }

      throw Exception(message);
    }

    final data = jsonDecode(response.body);

    if (data is! Map ||
        data['checkoutUrl'] is! String ||
        (data['checkoutUrl'] as String).isEmpty) {
      throw Exception('El servidor no devolvió una URL de pago válida.');
    }

    final checkoutUrl = Uri.tryParse(data['checkoutUrl'] as String);

    const allowedHosts = {
      'www.mercadopago.com',
      'sandbox.mercadopago.com',
      'www.mercadopago.com.mx',
      'sandbox.mercadopago.com.mx',
    };

    final isAllowedHost = checkoutUrl != null &&
        (allowedHosts.contains(checkoutUrl.host) ||
            checkoutUrl.host.endsWith('.mercadopago.com') ||
            checkoutUrl.host.endsWith('.mercadopago.com.mx'));

    if (checkoutUrl == null ||
        checkoutUrl.scheme != 'https' ||
        !isAllowedHost) {
      throw Exception('La URL de pago recibida no es válida.');
    }

    return (
      paymentId: data['paymentId'] as String,
      checkoutUrl: checkoutUrl.toString(),
    );
  }

  // Observar el estado de un pago específico.
  Stream<DocumentSnapshot<Map<String, dynamic>>> observarPago(
    String paymentId,
  ) {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Debes iniciar sesión para consultar el pago.');
    }

    return _firestore
        .collection('payments')
        .doc(paymentId)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerSuscripcionesUsuario() {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception(
        'Debes iniciar sesión para consultar tus suscripciones.',
      );
    }

    return _firestore
        .collection('subscriptions')
        .where('userId', isEqualTo: user.uid)
        .snapshots();
  }
}
