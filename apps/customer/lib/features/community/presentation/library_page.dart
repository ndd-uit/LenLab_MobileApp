import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  CustomerApi? api;
  Future<dynamic>? request;
  String? opening, error;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    api ??= CustomerApi(CustomerScope.of(context));
    request ??= api!.request('/library');
  }

  void reload() => setState(() {
    request = api!.request('/library');
  });
  Future<void> open(Map row) async {
    if (opening != null) return;
    setState(() {
      opening = row['id'] as String;
      error = null;
    });
    try {
      final result = await api!.request(
        '/library/${row['id']}/access',
        method: 'POST',
      );
      final uri = Uri.parse('${api!.baseUrl}${result['downloadPath']}');
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication))
        throw Exception('Không mở được tệp trên thiết bị.');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => opening = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Tài liệu đã mua'),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(error!, style: const TextStyle(color: Colors.red)),
          ),
        Expanded(
          child: FutureBuilder<dynamic>(
            future: request,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return Center(
                  child: TextButton(
                    onPressed: reload,
                    child: Text('${snapshot.error}\nThử lại'),
                  ),
                );
              final rows = snapshot.data as List;
              if (rows.isEmpty)
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Tài liệu PDF/video của sản phẩm đã mua sẽ xuất hiện sau khi thanh toán được xác nhận.',
                    ),
                  ),
                );
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final row = rows[i] as Map;
                  final product = row['products'] is Map
                      ? (row['products'] as Map)['name']
                      : '';
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        row['file_type'] == 'video'
                            ? Icons.video_library
                            : Icons.picture_as_pdf,
                      ),
                      title: Text(
                        (row['file_name'] ?? product ?? 'Tài liệu').toString(),
                      ),
                      subtitle: Text(product.toString()),
                      trailing: IconButton(
                        onPressed: opening == null ? () => open(row) : null,
                        tooltip: 'Mở tài liệu',
                        icon: const Icon(Icons.download),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
