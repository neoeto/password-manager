import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/security/password_tools.dart';
import '../../../main.dart';
import '../domain/vault_entry.dart';

class EntryListScreen extends ConsumerWidget {
  const EntryListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(vaultProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vault'),
        actions: [
          IconButton(
            onPressed: () => ref.read(vaultProvider).lock(),
            icon: const Icon(Icons.lock_person),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (value) =>
                  ref.read(vaultProvider).setSearchQuery(value),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search by site name',
              ),
            ),
          ),
          Expanded(
            child: vault.entries.isEmpty
                ? const Center(child: Text('No passwords saved yet.'))
                : ListView.builder(
                    itemCount: vault.entries.length,
                    itemBuilder: (context, index) {
                      final entry = vault.entries[index];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text(
                              entry.siteName.characters.first.toUpperCase(),
                            ),
                          ),
                          title: Text(entry.siteName),
                          subtitle: Text(
                            '${entry.username} • ${entry.category}',
                          ),
                          trailing: Icon(
                            entry.isFavorite ? Icons.star : Icons.chevron_right,
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  EntryDetailScreen(entryId: entry.id),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class EntryDetailScreen extends ConsumerWidget {
  const EntryDetailScreen({required this.entryId, super.key});

  final String entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<VaultEntry>(
      future: ref.read(vaultProvider).loadEntry(entryId),
      builder: (context, snapshot) {
        final entry = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(entry?.siteName ?? 'Password'),
            actions: [
              if (entry != null)
                IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => EntryFormScreen(existing: entry),
                    ),
                  ),
                ),
            ],
          ),
          body: entry == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _CopyTile(label: 'Username', value: entry.username),
                    _CopyTile(
                      label: 'Password',
                      value: entry.password,
                      obscure: true,
                    ),
                    ListTile(
                      title: const Text('Website'),
                      subtitle: Text(
                        entry.website.isEmpty ? 'Not set' : entry.website,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.open_in_new),
                        onPressed: entry.website.isEmpty
                            ? null
                            : () => launchUrl(Uri.parse(entry.website)),
                      ),
                    ),
                    ListTile(
                      title: const Text('Notes'),
                      subtitle: Text(entry.notes),
                    ),
                    ListTile(
                      title: const Text('Strength'),
                      subtitle: Text(evaluatePassword(entry.password).label),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.tonalIcon(
                      onPressed: () => _confirmDelete(context, ref, entry.id),
                      icon: const Icon(Icons.delete),
                      label: const Text('Delete entry'),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete password?'),
        content: const Text('This entry will be removed from local storage.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(vaultProvider).deleteEntry(id);
      if (context.mounted) Navigator.pop(context);
    }
  }
}

class EntryFormScreen extends ConsumerStatefulWidget {
  const EntryFormScreen({this.existing, super.key});

  final VaultEntry? existing;

  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen> {
  late final _site = TextEditingController(
    text: widget.existing?.siteName ?? '',
  );
  late final _username = TextEditingController(
    text: widget.existing?.username ?? '',
  );
  late final _password = TextEditingController(
    text: widget.existing?.password ?? '',
  );
  late final _website = TextEditingController(
    text: widget.existing?.website ?? '',
  );
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late final _category = TextEditingController(
    text: widget.existing?.category ?? 'General',
  );
  late var _favorite = widget.existing?.isFavorite ?? false;

  @override
  Widget build(BuildContext context) {
    final strength = evaluatePassword(_password.text);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add password' : 'Edit password'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _site,
            decoration: const InputDecoration(labelText: 'Site name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _username,
            decoration: const InputDecoration(labelText: 'Username'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Password',
              suffixIcon: IconButton(
                icon: const Icon(Icons.auto_fix_high),
                onPressed: () {
                  ref.read(vaultProvider).regeneratePassword();
                  _password.text = ref.read(vaultProvider).generatedPassword;
                  setState(() {});
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: strength.score / 5),
          Text('Strength: ${strength.label}'),
          const SizedBox(height: 12),
          TextField(
            controller: _website,
            decoration: const InputDecoration(labelText: 'Website'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _category,
            decoration: const InputDecoration(labelText: 'Category'),
          ),
          SwitchListTile(
            value: _favorite,
            onChanged: (value) => setState(() => _favorite = value),
            title: const Text('Favorite'),
          ),
          TextField(
            controller: _notes,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Notes'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _site.text.trim().isEmpty
                ? null
                : () async {
                    final entry = ref
                        .read(vaultProvider)
                        .buildEntry(
                          existing: widget.existing,
                          siteName: _site.text,
                          username: _username.text,
                          password: _password.text,
                          website: _website.text,
                          notes: _notes.text,
                          category: _category.text,
                          isFavorite: _favorite,
                        );
                    await ref.read(vaultProvider).saveEntry(entry);
                    if (context.mounted) Navigator.pop(context);
                  },
            child: const Text('Save encrypted entry'),
          ),
        ],
      ),
    );
  }
}

class _CopyTile extends StatefulWidget {
  const _CopyTile({
    required this.label,
    required this.value,
    this.obscure = false,
  });

  final String label;
  final String value;
  final bool obscure;

  @override
  State<_CopyTile> createState() => _CopyTileState();
}

class _CopyTileState extends State<_CopyTile> {
  var _visible = false;

  @override
  Widget build(BuildContext context) {
    final value = widget.obscure && !_visible ? '••••••••••••' : widget.value;
    return ListTile(
      title: Text(widget.label),
      subtitle: Text(value),
      trailing: Wrap(
        children: [
          if (widget.obscure)
            IconButton(
              onPressed: () => setState(() => _visible = !_visible),
              icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
            ),
          IconButton(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: widget.value)),
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
    );
  }
}
