import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../data/subscription_service.dart';

class MySubscriptionsScreen extends StatelessWidget {
  const MySubscriptionsScreen({super.key});

  String _formatearFecha(dynamic value) {
    if (value is Timestamp) {
      final date = value.toDate();

      final day = date.day.toString().padLeft(2, '0');
      final month = date.month.toString().padLeft(2, '0');
      final year = date.year;

      return '$day/$month/$year';
    }

    return 'Fecha pendiente';
  }

  int _obtenerTiempo(dynamic value) {
    return value is Timestamp
        ? value.millisecondsSinceEpoch
        : 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final service = SubscriptionService();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Mis suscripciones',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: service.obtenerSuscripcionesUsuario(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 48,
                        color: colorScheme.error,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'No se pudieron cargar tus suscripciones.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            final subscriptions =
                snapshot.data?.docs.toList() ?? [];

            subscriptions.sort((a, b) {
              final timeA = _obtenerTiempo(
                a.data()['createdAt'],
              );

              final timeB = _obtenerTiempo(
                b.data()['createdAt'],
              );

              return timeB.compareTo(timeA);
            });

            final activeSubscriptions = subscriptions.where(
              (doc) => doc.data()['status'] == 'active',
            ).toList();

            activeSubscriptions.sort((a, b) {
              final timeA = _obtenerTiempo(
                a.data()['createdAt'],
              );

              final timeB = _obtenerTiempo(
                b.data()['createdAt'],
              );

              return timeB.compareTo(timeA);
            });

            final activeSubscription =
                activeSubscriptions.isNotEmpty
                    ? activeSubscriptions.first
                    : null;

            return LayoutBuilder(
              builder: (context, constraints) {
                final isLandscape =
                    constraints.maxWidth > constraints.maxHeight &&
                    constraints.maxWidth >= 600;

                final isTablet = constraints.maxWidth >= 700;

                final horizontalPadding =
                    isTablet ? 28.0 : 18.0;

                if (subscriptions.isEmpty) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 500,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: _buildEmptyState(
                          context,
                          theme,
                          colorScheme,
                        ),
                      ),
                    ),
                  );
                }

                if (isLandscape) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 1200,
                      ),
                      child: Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: SingleChildScrollView(
                              padding: EdgeInsets.all(
                                horizontalPadding,
                              ),
                              child: _buildCurrentPlanSection(
                                context,
                                activeSubscription,
                                colorScheme,
                                theme,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(
                                8,
                                horizontalPadding,
                                horizontalPadding,
                                horizontalPadding,
                              ),
                              child: _buildHistorySection(
                                context,
                                subscriptions,
                                theme,
                              ),
                            ),
                          ),
                        ],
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
                      padding: EdgeInsets.all(
                        horizontalPadding,
                      ),
                      children: [
                        _buildCurrentPlanSection(
                          context,
                          activeSubscription,
                          colorScheme,
                          theme,
                        ),
                        const SizedBox(height: 28),
                        _buildHistorySection(
                          context,
                          subscriptions,
                          theme,
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.card_membership_outlined,
          size: 68,
          color: colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 18),
        Text(
          'Aún no tienes suscripciones',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Cuando selecciones un plan, aparecerá aquí su información.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildCurrentPlanSection(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>>? activeSubscription,
    ColorScheme colorScheme,
    ThemeData theme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Plan actual',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 14),
        if (activeSubscription != null)
          _buildSubscriptionCard(
            context,
            activeSubscription.data(),
            isActive: true,
          )
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No tienes un plan activo actualmente.',
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildHistorySection(
    BuildContext context,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> subscriptions,
    ThemeData theme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Historial de suscripciones',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 14),
        ...subscriptions.map((doc) {
          final data = doc.data();

          return _buildSubscriptionCard(
            context,
            data,
            isActive: data['status'] == 'active',
          );
        }),
      ],
    );
  }

  Widget _buildSubscriptionCard(
    BuildContext context,
    Map<String, dynamic> data, {
    required bool isActive,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final planName =
        data['planName'] as String? ?? 'Plan desconocido';

    final price =
        (data['price'] as num?)?.toInt() ?? 0;

    final status =
        data['status'] as String? ?? 'unknown';

    final paymentStatus =
        data['paymentStatus'] as String? ?? 'unknown';

    final statusText = status == 'active'
        ? 'Activa'
        : status == 'replaced'
            ? 'Reemplazada'
            : status == 'cancelled'
                ? 'Cancelada'
                : status;

    final statusColor = status == 'active'
        ? Colors.green
        : colorScheme.onSurfaceVariant;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isActive
              ? colorScheme.primary
              : colorScheme.outlineVariant,
          width: isActive ? 2 : 1,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 300;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    color: colorScheme.primary,
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      planName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        statusText,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              Text(
                price == 0 ? 'Gratis' : '\$$price MXN / mes',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
              ),

              const SizedBox(height: 12),

              Divider(color: colorScheme.outlineVariant),

              const SizedBox(height: 8),

              _buildDetailRow(
                'Fecha de registro',
                _formatearFecha(data['createdAt']),
                compact: compact,
              ),

              const SizedBox(height: 12),

              _buildDetailRow(
                'Tipo de operación',
                paymentStatus == 'simulated'
                    ? 'Pago simulado'
                    : paymentStatus == 'not_required'
                        ? 'Sin costo'
                        : paymentStatus,
                compact: compact,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDetailRow(
    String label,
    String value, {
    required bool compact,
  }) {
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.start,
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            softWrap: true,
          ),
        ),
      ],
    );
  }
}
