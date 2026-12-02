import 'package:flutter/material.dart';

import '../../../../app/customer_scope.dart';
import '../../../../shared/data/customer_api.dart';

class ApiBanners extends StatefulWidget {
  const ApiBanners({super.key});
  @override
  State<ApiBanners> createState() => _ApiBannersState();
}

class _ApiBannersState extends State<ApiBanners> {
  Future<dynamic>? request;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    request ??= CustomerApi(CustomerScope.of(context))
        .request('/content/banners', authenticated: false);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: request,
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const SizedBox.shrink();
      final rows = snapshot.data as List;
      return Column(
        children: [
          for (final row in rows)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  final link = row['link'] as String?;
                  if (const [
                    '/products',
                    '/blogs',
                    '/custom-orders',
                    '/vouchers',
                    '/chat',
                  ].contains(link))
                    Navigator.pushNamed(context, link!);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Image.network(
                      row['image'] as String,
                      height: 140,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(row['title'] as String),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
