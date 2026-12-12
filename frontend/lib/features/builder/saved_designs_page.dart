import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import '../../app/theme/charmpion_theme.dart';
import 'kind_icon.dart';
import 'charm_builder_page.dart';

class SavedDesignsPage extends StatefulWidget {
  const SavedDesignsPage({super.key});
  @override
  State<SavedDesignsPage> createState() => _SavedDesignsPageState();
}

class _SavedDesignsPageState extends State<SavedDesignsPage> {
  final box = GetStorage();
  List<Map<String, dynamic>> designs = [];

  @override
  void initState() {
    super.initState();
    designs = List<Map<String, dynamic>>.from(box.read('design_drafts') ?? []);
  }

  void remove(int index) => setState(() {
        designs.removeAt(index);
        box.write('design_drafts', designs);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: const Text('Bộ sưu tập thiết kế',
                style: TextStyle(fontWeight: FontWeight.w800))),
        body: designs.isEmpty
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.auto_awesome,
                          color: CharmpionPalette.heaven, size: 48),
                      const SizedBox(height: 12),
                      const Text('Ý tưởng xinh của bạn sẽ nằm ở đây.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: CharmpionPalette.ink,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 14),
                      FilledButton(
                          onPressed: () => Get.back(),
                          style: FilledButton.styleFrom(
                              backgroundColor: CharmpionPalette.sea),
                          child: const Text('Bắt đầu thiết kế')),
                    ])))
            : ListView.separated(
                padding: const EdgeInsets.all(18),
                itemCount: designs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final design = designs[index];
                  final kind = designKinds.firstWhere(
                      (item) => item.id == design['kind'],
                      orElse: () => designKinds.first);
                  final count =
                      ((design['charm_ids'] ?? design['pieces']) as List? ?? [])
                          .length;
                  return Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15, vertical: 8),
                      leading: CircleAvatar(
                          backgroundColor:
                              CharmpionPalette.blush.withValues(alpha: .32),
                          child: KindIcon(kind.id,
                              color: CharmpionPalette.deepSea, size: 22)),
                      title: Text(
                          design['base'] == null
                              ? '${kind.title} · $count charm'
                              : '${kind.title} · ${design['base']} · $count charm',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: CharmpionPalette.ink)),
                      subtitle: Text(
                          'Tạm tính ${design['price'] ?? kind.basePrice} ₫',
                          style: const TextStyle(
                              color: CharmpionPalette.mutedInk)),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'open') {
                            Get.to(() => const CharmBuilderPage(), arguments: {
                              'kind': design['kind'],
                              if (design['base_id'] != null)
                                'base_id': design['base_id'],
                              if (design['charm_ids'] != null)
                                'charm_ids': design['charm_ids']
                              else
                                'pieces': design['pieces']
                            });
                          }
                          if (value == 'delete') remove(index);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'open', child: Text('Mở để chỉnh sửa')),
                          PopupMenuItem(
                              value: 'delete', child: Text('Xóa bản lưu')),
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
}
