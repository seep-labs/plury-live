// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../catalog.dart';
import '../model_store.dart';
import 'format.dart';

/// The models on this phone, to delete the ones no longer needed.
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key, required this.catalog, required this.store});

  final Catalog catalog;
  final ModelStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Downloaded languages')),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final packs = [
          for (final pack in catalog.packs.values)
            if (pack.id != catalog.vad.id && store.has(pack)) pack,
        ];
        if (packs.isEmpty) return const Center(child: Text('Nothing downloaded yet.'));
        final size = packs.fold(0, (sum, pack) => sum + pack.size);
        return ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Text(
                'Delete what you no longer need. Downloading all of it again takes ${megabytes(size)}.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            for (final pack in packs)
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(24, 4, 12, 4),
                title: Text(catalog.describe(pack)),
                subtitle: Text(megabytes(pack.size)),
                trailing: IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => store.delete(pack),
                ),
              ),
          ],
        );
      },
    ),
  );
}
