import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/guitar_tab.dart';
import '../services/library_service.dart';
import 'player_screen.dart';

/// Librería interna: lista, importa, renombra y elimina tablaturas.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();

    return Scaffold(
      backgroundColor: const Color(0xFF11141B),
      appBar: AppBar(
        title: const Text('Guitar Hands · Mis tablaturas'),
        backgroundColor: const Color(0xFF1B2030),
        foregroundColor: Colors.white,
      ),
      body: !library.isLoaded
          ? const Center(child: CircularProgressIndicator())
          : library.entries.isEmpty
              ? const _EmptyState()
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: library.entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) =>
                      _TabTile(entry: library.entries[i]),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _importTab(context),
        backgroundColor: Colors.amberAccent,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.upload_file),
        label: const Text('Importar .txt'),
      ),
    );
  }

  static Future<void> _importTab(BuildContext context) async {
    final library = context.read<LibraryService>();
    final messenger = ScaffoldMessenger.of(context);

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'tab'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    String content;
    if (file.bytes != null) {
      content = utf8.decode(file.bytes!, allowMalformed: true);
    } else if (file.path != null) {
      content = await File(file.path!).readAsString();
    } else {
      return;
    }

    final name = file.name.replaceAll(RegExp(r'\.(txt|tab)$'), '');
    final entry = await library.importText(content, fallbackTitle: name);
    messenger.showSnackBar(
      SnackBar(
        content: Text(entry == null
            ? 'El archivo no contiene una tablatura reconocible.'
            : 'Importada: ${entry.title}'),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14FFD740),
                    blurRadius: 32,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset(
                  'assets/images/empty_state.png',
                  width: 250,
                  height: 250,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'Tu librería está vacía',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Importa una tablatura en formato .txt o .tab\npara comenzar a practicar con el mástil animado.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white54,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 48), // Espacio de cortesía para no colisionar con el FAB
          ],
        ),
      ),
    );
  }
}

class _TabTile extends StatelessWidget {
  final TabLibraryEntry entry;

  const _TabTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF1B2030),
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Colors.amberAccent,
          child: Icon(Icons.music_note, color: Colors.black),
        ),
        title: Text(entry.title,
            style: const TextStyle(color: Colors.white),
            overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'Añadida el ${entry.addedAt.day}/${entry.addedAt.month}/${entry.addedAt.year}',
          style: const TextStyle(color: Colors.white38, fontSize: 12),
        ),
        trailing: PopupMenuButton<String>(
          iconColor: Colors.white54,
          onSelected: (action) => _onAction(context, action),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'rename', child: Text('Renombrar')),
            PopupMenuItem(value: 'delete', child: Text('Eliminar')),
          ],
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => PlayerScreen(entry: entry)),
        ),
      ),
    );
  }

  Future<void> _onAction(BuildContext context, String action) async {
    final library = context.read<LibraryService>();
    switch (action) {
      case 'rename':
        final controller = TextEditingController(text: entry.title);
        final newTitle = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Renombrar tablatura'),
            content: TextField(controller: controller, autofocus: true),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, controller.text),
                child: const Text('Guardar'),
              ),
            ],
          ),
        );
        if (newTitle != null && newTitle.trim().isNotEmpty) {
          await library.rename(entry, newTitle);
        }
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Eliminar tablatura'),
            content: Text('¿Eliminar "${entry.title}" de tu librería?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await library.delete(entry);
        }
    }
  }
}
