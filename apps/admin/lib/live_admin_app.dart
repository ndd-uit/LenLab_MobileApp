import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'data/admin_api.dart';
import 'features/operations/resource_page.dart';
import 'features/operations/operations_page.dart';

class LiveAdminApp extends StatefulWidget {
  const LiveAdminApp({super.key});
  @override
  State<LiveAdminApp> createState() => _LiveAdminAppState();
}

class _LiveAdminAppState extends State<LiveAdminApp> {
  final api = AdminApi();
  @override
  void dispose() {
    api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LENLAB Admin',
    theme: P2.theme(),
    debugShowCheckedModeBanner: false,
    home: ListenableBuilder(
      listenable: api,
      builder: (context, _) =>
          api.token == null ? LiveAdminLogin(api: api) : AdminHome(api: api),
    ),
  );
}

class LiveAdminLogin extends StatefulWidget {
  const LiveAdminLogin({super.key, required this.api});
  final AdminApi api;
  @override
  State<LiveAdminLogin> createState() => _LiveAdminLoginState();
}

class _LiveAdminLoginState extends State<LiveAdminLogin> {
  final email = TextEditingController(), password = TextEditingController();
  String? error;
  bool busy = false;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.login(email.text, password.text);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'LENLAB · Quản trị',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email quản trị',
                    ),
                  ),
                  TextField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Mật khẩu'),
                    onSubmitted: (_) => login(),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: busy ? null : login,
                    child: Text(busy ? 'Đang đăng nhập…' : 'Đăng nhập'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class AdminHome extends StatefulWidget {
  const AdminHome({super.key, required this.api});
  final AdminApi api;
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  late Future<List<dynamic>> request = load();
  Future<List<dynamic>> load() => Future.wait([
    widget.api.request('/admin/dashboard'),
    widget.api.request('/admin/manage/metadata'),
  ]);
  void reload() => setState(() => request = load());
  void open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('LENLAB · ${widget.api.name}'),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
        TextButton(
          onPressed: widget.api.logout,
          child: const Text('Đăng xuất'),
        ),
      ],
    ),
    body: FutureBuilder<List<dynamic>>(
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
        final stats = snapshot.data![0] as Map;
        final resources = snapshot.data![1] as Map;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final metric in <(String, String)>[
                  ('Doanh thu', money(stats['totalRevenue'] as num)),
                  ('Sản phẩm', '${stats['totalProducts']}'),
                  ('Đơn đang xử lý', '${stats['activeOrders']}'),
                  ('Custom chờ báo giá', '${stats['pendingCustomRequests']}'),
                  ('Biến thể sắp hết', '${stats['lowStock']}'),
                ])
                  SizedBox(
                    width: 220,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(metric.$1),
                            Text(
                              metric.$2,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in <(String, String, IconData)>[
                  ('Đơn hàng', 'orders', Icons.local_shipping_outlined),
                  ('Yêu cầu custom', 'customs', Icons.design_services_outlined),
                  ('Khách hàng và hỗ trợ', 'users', Icons.people_outline),
                ])
                  SizedBox(
                    width: 300,
                    child: Card(
                      child: ListTile(
                        leading: Icon(item.$3),
                        title: Text(item.$1),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open(
                          OperationsPage(api: widget.api, kind: item.$2),
                        ),
                      ),
                    ),
                  ),
                for (final entry in resources.entries)
                  SizedBox(
                    width: 300,
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.edit_note),
                        title: Text(entry.value['label'] as String),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open(
                          AdminResourcePage(
                            api: widget.api,
                            resource: entry.key as String,
                            definition: entry.value as Map,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
