import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/theme/charmpion_theme.dart';

/// Credits for charm pictures cut from openly licensed photos, as their
/// licences (CC BY, CC BY-SA) require.
class CharmCreditsPage extends StatelessWidget {
  const CharmCreditsPage({super.key});

  Future<List<Map<String, dynamic>>> _load() async {
    final text = await rootBundle.loadString('assets/credits/charm_photos.json');
    return [
      for (final row in jsonDecode(text) as List) Map<String, dynamic>.from(row)
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Nguồn ảnh charm')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _load(),
          builder: (context, snapshot) {
            final rows = snapshot.data;
            if (rows == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const Text(
                    'Một số ảnh charm được cắt từ ảnh chụp chia sẻ theo giấy phép Creative Commons. Cảm ơn các tác giả:',
                    style: TextStyle(color: CharmpionPalette.mutedInk)),
                const SizedBox(height: 8),
                for (final row in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${row['charm']}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '"${row['title']}" – ${row['creator']}\n'
                        '${row['license']} · ${row['changes']}'),
                    isThreeLine: true,
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => launchUrl(Uri.parse('${row['source_url']}'),
                        mode: LaunchMode.externalApplication),
                  ),
              ],
            );
          },
        ),
      );
}
