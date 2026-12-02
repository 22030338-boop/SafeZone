import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../providers/profile_provider.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../../core/services/cloudinary_service.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String currentName,
    String uid,
  ) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => EditNameDialog(initialName: currentName),
    );

    if (newName == null || newName.trim().isEmpty) return;

    try {
      await ref.read(profileServiceProvider).updateName(newName);
      ref.invalidate(profileDataProvider(uid));

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nombre actualizado correctamente.'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo actualizar el nombre: $e'),
        ),
      );
    }
  }

  Future<void> _changePhoto(
    BuildContext context,
    WidgetRef ref,
    String uid,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final canEditPhoto = user.providerData.any(
      (provider) => provider.providerId == 'password',
    );

    if (!canEditPhoto) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No puedes cambiar la fotografía de esta cuenta.',
          ),
        ),
      );
      return;
    }

    bool loadingDialogOpen = false;

    try {
      final picker = ImagePicker();

      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1200,
      );

      if (image == null || !context.mounted) return;

      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Expanded(
                  child: Text('Subiendo fotografía...'),
                ),
              ],
            ),
          ),
        ),
      );

      loadingDialogOpen = true;

      final photoUrl = await CloudinaryService.uploadFile(image);

      await ref.read(profileServiceProvider).updatePhoto(photoUrl);

      ref.invalidate(profileDataProvider(uid));

      if (!context.mounted) return;

      Navigator.of(context, rootNavigator: true).pop();
      loadingDialogOpen = false;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Fotografía actualizada correctamente.'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      if (loadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo actualizar la fotografía: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(
          child: Text('No hay una sesión activa.'),
        ),
      );
    }

    final profileAsync = ref.watch(profileDataProvider(user.uid));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi perfil'),
      ),
      body: SafeArea(
        child: profileAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(),
          ),
          error: (error, stackTrace) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Error al cargar el perfil: $error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (profile) {
            if (profile == null) {
              return const Center(
                child: Text('No se encontró tu perfil.'),
              );
            }

            final name =
                profile['name'] as String? ?? 'Usuario SafeZone';

            final email =
                profile['email'] as String? ?? user.email ?? '';

            final photoUrl = profile['photoUrl'] as String?;

            final provider =
                profile['provider'] as String? ?? 'password';

            final canEditPhoto = user.providerData.any(
              (provider) => provider.providerId == 'password',
            );

            return LayoutBuilder(
              builder: (context, constraints) {
                final isLandscape =
                    constraints.maxWidth > constraints.maxHeight &&
                    constraints.maxWidth >= 500;

                final isTablet = constraints.maxWidth >= 600;

                final horizontalPadding = isTablet ? 28.0 : 20.0;

                final profileHeader = _buildProfileHeader(
                  context,
                  name,
                  email,
                  photoUrl,
                  canEditPhoto,
                  user.uid,
                  ref,
                  isLandscape,
                );

                final accountInformation = _buildAccountInformation(
                  context,
                  user,
                  name,
                  email,
                  provider,
                  ref,
                );

                if (isLandscape) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 1100,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: SingleChildScrollView(
                              padding: EdgeInsets.all(
                                horizontalPadding,
                              ),
                              child: profileHeader,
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
                              child: accountInformation,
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
                      maxWidth: 800,
                    ),
                    child: ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                        vertical: 24,
                      ),
                      children: [
                        profileHeader,
                        const SizedBox(height: 32),
                        accountInformation,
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

  Widget _buildProfileHeader(
    BuildContext context,
    String name,
    String email,
    String? photoUrl,
    bool canEditPhoto,
    String uid,
    WidgetRef ref,
    bool isLandscape,
  ) {
    final avatarRadius = isLandscape ? 45.0 : 60.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.bottomRight,
          children: [
            CircleAvatar(
              radius: avatarRadius,
              backgroundColor:
                  Theme.of(context).colorScheme.primaryContainer,
              backgroundImage: photoUrl != null && photoUrl.isNotEmpty
                  ? NetworkImage(photoUrl)
                  : null,
              child: photoUrl == null || photoUrl.isEmpty
                  ? Icon(
                      Icons.person,
                      size: avatarRadius * 1.1,
                    )
                  : null,
            ),
            if (canEditPhoto)
              Positioned(
                right: 0,
                bottom: 0,
                child: IconButton.filled(
                  tooltip: 'Cambiar fotografía',
                  onPressed: () => _changePhoto(
                    context,
                    ref,
                    uid,
                  ),
                  icon: const Icon(Icons.camera_alt),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          email,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }

  Widget _buildAccountInformation(
    BuildContext context,
    User user,
    String name,
    String email,
    String provider,
    WidgetRef ref,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Información de la cuenta',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _buildInfoTile(
                icon: Icons.person_outline,
                title: 'Nombre',
                subtitle: name,
                trailing: IconButton(
                  tooltip: 'Editar nombre',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editName(
                    context,
                    ref,
                    name,
                    user.uid,
                  ),
                ),
              ),
              const Divider(height: 1),
              _buildInfoTile(
                icon: Icons.email_outlined,
                title: 'Correo electrónico',
                subtitle: email,
              ),
              const Divider(height: 1),
              _buildInfoTile(
                icon: Icons.verified_user_outlined,
                title: 'Correo verificado',
                subtitle: user.emailVerified ? 'Sí' : 'No',
                trailing: Icon(
                  user.emailVerified
                      ? Icons.check_circle
                      : Icons.warning_amber,
                  color: user.emailVerified
                      ? Colors.green
                      : Colors.orange,
                ),
              ),
              const Divider(height: 1),
              _buildInfoTile(
                icon: Icons.login,
                title: 'Método de acceso',
                subtitle: provider,
              ),
              const Divider(height: 1),
              _buildInfoTile(
                icon: Icons.fingerprint,
                title: 'Identificador de usuario',
                subtitle: user.uid,
                maxLines: 2,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () async {
            await ref.read(authServiceProvider).logout();
          },
          icon: const Icon(Icons.logout),
          label: const Text('Cerrar sesión'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoTile({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    int maxLines = 3,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        subtitle,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        softWrap: true,
      ),
      trailing: trailing,
      isThreeLine: maxLines > 2,
    );
  }
}

class EditNameDialog extends StatefulWidget {
  final String initialName;

  const EditNameDialog({
    super.key,
    required this.initialName,
  });

  @override
  State<EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<EditNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(
      text: widget.initialName,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar nombre'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 400,
        ),
        child: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nombre',
            hintText: 'Escribe tu nombre',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(context).pop(
              _controller.text.trim(),
            );
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
