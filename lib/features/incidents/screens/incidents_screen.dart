import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/incident_provider.dart';

class IncidentsScreen extends ConsumerWidget {
  const IncidentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incidentsAsync = ref.watch(incidentsStreamProvider);
    final mediaQuery = MediaQuery.of(context);

    final isLandscape =
        mediaQuery.orientation == Orientation.landscape &&
        mediaQuery.size.width >= 600;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Incidentes reportados'),
      ),
      body: incidentsAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(),
        ),
        error: (error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No se pudieron cargar los incidentes.\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (snapshot) {
          final incidents = snapshot.docs;

          if (incidents.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.report_gmailerrorred_outlined,
                    size: 65,
                    color: Colors.grey,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'No hay incidentes registrados.',
                    style: TextStyle(fontSize: 16),
                  ),
                ],
              ),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1100
                  ? 3
                  : constraints.maxWidth >= 600
                      ? 2
                      : 1;

              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(incidentsStreamProvider);
                },
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 1500,
                    ),
                    child: columns == 1
                        ? ListView.builder(
                            padding: const EdgeInsets.all(16),
                            physics:
                                const AlwaysScrollableScrollPhysics(),
                            itemCount: incidents.length,
                            itemBuilder: (context, index) {
                              final incident =
                                  incidents[index].data();

                              return _IncidentCard(
                                incident: incident,
                                isLandscape: isLandscape,
                              );
                            },
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.all(16),
                            physics:
                                const AlwaysScrollableScrollPhysics(),
                            itemCount: incidents.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                              mainAxisExtent: 430,
                            ),
                            itemBuilder: (context, index) {
                              final incident =
                                  incidents[index].data();

                              return _IncidentCard(
                                incident: incident,
                                isLandscape: isLandscape,
                                compact: true,
                              );
                            },
                          ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _IncidentCard extends StatelessWidget {
  final Map<String, dynamic> incident;
  final bool isLandscape;
  final bool compact;

  const _IncidentCard({
    required this.incident,
    this.isLandscape = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final photoUrl = incident['photoUrl'] as String?;
    final title = incident['title'] ?? 'Sin título';
    final category = incident['category'] ?? 'Sin categoría';
    final description = incident['description'] ?? '';
    final status = incident['status'] ?? 'pending';

    final timestamp = incident['createdAt'] as Timestamp?;
    final date = timestamp?.toDate();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final imageHeight = compact ? 155.0 : 190.0;

    return Card(
      margin: compact
          ? EdgeInsets.zero
          : const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photoUrl != null && photoUrl.isNotEmpty)
            CachedNetworkImage(
              imageUrl: photoUrl,
              height: imageHeight,
              width: double.infinity,
              fit: BoxFit.cover,
              placeholder: (context, url) => SizedBox(
                height: imageHeight,
                child: const Center(
                  child: CircularProgressIndicator(),
                ),
              ),
              errorWidget: (context, url, error) => SizedBox(
                height: imageHeight,
                child: const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 35,
                  ),
                ),
              ),
            ),

          Expanded(
            child: Padding(
              padding: EdgeInsets.all(compact ? 12 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _StatusChip(status: status),
                    ],
                  ),

                  const SizedBox(height: 8),

                  Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 12),

                  Expanded(
                    child: SingleChildScrollView(
                      child: Text(
                        description,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (date != null)
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${date.day}/${date.month}/${date.year} '
                            '${date.hour.toString().padLeft(2, '0')}:'
                            '${date.minute.toString().padLeft(2, '0')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 8),

                  Row(
                    children: [
                      const Icon(
                        Icons.person_outline,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          incident['userName'] ?? 'Usuario SafeZone',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final isResolved = status == 'resolved';

    return Chip(
      avatar: Icon(
        isResolved ? Icons.check_circle : Icons.pending,
        size: 16,
        color: isResolved ? Colors.green : Colors.orange,
      ),
      label: Text(
        isResolved ? 'Resuelto' : 'Pendiente',
        style: const TextStyle(fontSize: 11),
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}
