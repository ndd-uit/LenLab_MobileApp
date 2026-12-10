import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../app/customer_scope.dart';
import '../../../catalog/data/api_lenlab_repository.dart';
import 'home_categories.dart';

class HomeApiCategories extends StatefulWidget {
  const HomeApiCategories({super.key});
  @override
  HomeApiCategoriesState createState() => HomeApiCategoriesState();
}

class HomeApiCategoriesState extends State<HomeApiCategories> {
  Future<List<dynamic>>? request;
  ApiLenlabRepository? repository;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = CustomerScope.of(context).repository as ApiLenlabRepository;
    if (!identical(next, repository)) {
      repository = next;
      request = next.categories();
    }
  }

  Future<void> reload() async {
    final next = repository!.categories();
    setState(() {
      request = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
    future: request,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        return EmptyPanel(
          'Không thể tải danh mục',
          action: P2Button(
            'Thử lại',
            onPressed: () {
              setState(() => request = repository!.categories());
            },
          ),
        );
      }
      final rows = snapshot.data!.whereType<Map>().toList();
      return HomeCategories(
        labels: [for (final row in rows) row['name'] as String],
        icons: {
          for (final row in rows)
            row['name'] as String: row['icon'] as String? ?? 'default',
        },
      );
    },
  );
}
