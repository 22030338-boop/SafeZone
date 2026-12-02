
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/subscription_service.dart';

class SubscriptionConfirmationScreen extends StatefulWidget {
  final String planId;
  final String planName;
  final int price;

  const SubscriptionConfirmationScreen({
    super.key,
    required this.planId,
    required this.planName,
    required this.price,
  });

  @override
  State<SubscriptionConfirmationScreen> createState() =>
      _SubscriptionConfirmationScreenState();
}

class _SubscriptionConfirmationScreenState
    extends State<SubscriptionConfirmationScreen> {
  final SubscriptionService _subscriptionService =
      SubscriptionService();

  bool _isLoading = false;
  String? _pendingPaymentId;

  bool get _isFreePlan => widget.planId == 'free';

  Future<void> _mostrarEstadoPago(String paymentId) async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StreamBuilder<
            DocumentSnapshot<Map<String, dynamic>>>(
          stream: _subscriptionService.observarPago(paymentId),
          builder: (context, snapshot) {
            final paymentData = snapshot.data?.data();
            final status =
                paymentData?['status'] as String? ?? 'pending';

            final isApproved = status == 'approved';
            final isRejected =
                status == 'rejected' || status == 'cancelled';

            final hasError = snapshot.hasError;

            String title;
            String message;
            IconData icon;
            Color iconColor;

            if (hasError) {
              title = 'Error de consulta';
              message =
                  'No se pudo consultar el estado del pago. '
                  'Puedes cerrar esta ventana e intentarlo nuevamente.';
              icon = Icons.error_outline;
              iconColor = Colors.red;
            } else if (isApproved) {
              title = '¡Pago confirmado!';
              message =
                  'Mercado Pago confirmó tu pago. '
                  'Tu plan ${widget.planName} ya está activado.';
              icon = Icons.check_circle;
              iconColor = Colors.green;
            } else if (isRejected) {
              title = 'Pago no aprobado';
              message =
                  'El pago no fue aprobado. '
                  'Puedes consultar los detalles en Mercado Pago.';
              icon = Icons.cancel_outlined;
              iconColor = Colors.red;
            } else {
              title = 'Esperando confirmación';
              message =
                  'El pago de tu plan ${widget.planName} '
                  'todavía está pendiente de confirmación.\n\n'
                  'Cuando nuestro servidor confirme el pago, '
                  'esta ventana se actualizará automáticamente.';
              icon = Icons.hourglass_top;
              iconColor = Colors.orange;
            }

            return AlertDialog(
              scrollable: true,
              icon: Icon(
                icon,
                color: iconColor,
                size: 52,
              ),
              title: Text(title),
              content: Text(message),
              actions: [
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);

                    if (isApproved && mounted) {
                      Navigator.pop(context);
                      Navigator.pop(context);
                    }
                  },
                  child: Text(
                    isApproved ? 'Ir a la tienda' : 'Cerrar',
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _confirmarSuscripcion() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      if (_pendingPaymentId != null) {
        await _mostrarEstadoPago(_pendingPaymentId!);
        return;
      }

      if (_isFreePlan) {
        final subscriptionId =
            await _subscriptionService.crearSuscripcion(
          planId: widget.planId,
          planName: widget.planName,
          price: widget.price,
        );

        if (!mounted) return;

        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            return AlertDialog(
              scrollable: true,
              icon: const Icon(
                Icons.check_circle,
                color: Colors.green,
                size: 52,
              ),
              title: const Text('¡Suscripción activada!'),
              content: Text(
                'Tu plan ${widget.planName} se ha registrado '
                'correctamente en SafeZone.\n\n'
                'Identificador: $subscriptionId',
              ),
              actions: [
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    Navigator.pop(context);
                    Navigator.pop(context);
                  },
                  child: const Text('Finalizar'),
                ),
              ],
            );
          },
        );
      } else {
        final payment =
            await _subscriptionService.crearPreferenciaPago(
          planId: widget.planId,
        );

        if (!mounted) return;

        setState(() {
          _pendingPaymentId = payment.paymentId;
        });

        final uri = Uri.parse(payment.checkoutUrl);

        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );

        if (!launched) {
          throw Exception(
            'No fue posible abrir Mercado Pago en el navegador.',
          );
        }

        if (!mounted) return;

        await _mostrarEstadoPago(payment.paymentId);
      }
    } catch (error) {
      debugPrint('[SUBSCRIPTION] ERROR: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo procesar la solicitud: $error',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildPresentation(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.verified_user_outlined,
            size: 55,
            color: colorScheme.onPrimaryContainer,
          ),
          const SizedBox(height: 14),
          Text(
            '¡Ya casi terminamos!',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _isFreePlan
                ? 'Confirma los detalles para activar '
                    'tu plan gratuito.'
                : 'Confirma los detalles para continuar '
                    'con el pago de tu plan.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionSummary(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Resumen de la suscripción',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.planName,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 18),
              _buildSummaryRow(
                'Precio',
                widget.price == 0
                    ? 'Gratis'
                    : '\$${widget.price} MXN',
              ),
              const SizedBox(height: 14),
              _buildSummaryRow(
                'Periodicidad',
                widget.price == 0 ? 'Sin costo' : 'Mensual',
              ),
              const SizedBox(height: 14),
              Divider(color: colorScheme.outlineVariant),
              const SizedBox(height: 10),
              _buildSummaryRow(
                _isFreePlan ? 'Total' : 'Total a pagar',
                widget.price == 0
                    ? 'Gratis'
                    : '\$${widget.price} MXN',
                isTotal: true,
                theme: theme,
                colorScheme: colorScheme,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isTotal = false,
    ThemeData? theme,
    ColorScheme? colorScheme,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: isTotal
                ? const TextStyle(fontWeight: FontWeight.bold)
                : null,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: isTotal
                ? theme?.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme?.primary,
                  )
                : const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildInformation(ColorScheme colorScheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isFreePlan
                  ? 'El plan gratuito no requiere ningún '
                      'pago y se activará directamente.'
                  : 'Serás redirigido a Mercado Pago Sandbox. '
                      'Esta es una prueba académica: utiliza '
                      'las credenciales de prueba y no realices '
                      'pagos con tarjetas reales.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _isLoading
                ? null
                : _confirmarSuscripcion,
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                : Icon(
                    _isFreePlan
                        ? Icons.check_circle_outline
                        : _pendingPaymentId != null
                            ? Icons.refresh
                            : Icons.payment,
                  ),
            label: Text(
              _isLoading
                  ? 'Procesando...'
                  : _isFreePlan
                      ? 'Activar plan gratuito'
                      : _pendingPaymentId != null
                          ? 'Consultar estado del pago'
                          : 'Continuar al pago',
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: _isLoading
                ? null
                : () => Navigator.pop(context),
            child: const Text('Volver al carrito'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Confirmar suscripción',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isLandscape =
                constraints.maxWidth > constraints.maxHeight &&
                constraints.maxWidth >= 600;

            if (isLandscape) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 1200,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              children: [
                                _buildPresentation(
                                  context,
                                  theme,
                                  colorScheme,
                                ),
                                const SizedBox(height: 24),
                                _buildSubscriptionSummary(
                                  context,
                                  theme,
                                  colorScheme,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              children: [
                                _buildInformation(colorScheme),
                                const SizedBox(height: 24),
                                _buildActions(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 850,
                ),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _buildPresentation(
                      context,
                      theme,
                      colorScheme,
                    ),
                    const SizedBox(height: 28),
                    _buildSubscriptionSummary(
                      context,
                      theme,
                      colorScheme,
                    ),
                    const SizedBox(height: 22),
                    _buildInformation(colorScheme),
                    const SizedBox(height: 28),
                    _buildActions(),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
