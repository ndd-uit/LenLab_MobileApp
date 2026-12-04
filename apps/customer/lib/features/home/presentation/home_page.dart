import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lenlab_customer/shared/navigation/customer_drawer.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/widgets/catalog_products.dart';

import '../data/home_content.dart';
import 'widgets/home_header.dart';
import 'widgets/api_banners.dart';
import 'widgets/home_categories.dart';
import 'widgets/home_section_heading.dart';
import 'widgets/home_featured_card.dart';
import 'widgets/home_campaign.dart';
import 'widgets/home_footer.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, this.copyrightYear});
  final int? copyrightYear;
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const CustomerDrawer(),
    drawerScrimColor: const Color(0x996E6E6D),
    appBar: const HomeHeader(),
    body: SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('home-scroll'),
        child: HomeContent(copyrightYear: copyrightYear),
      ),
    ),
  );
}

/// Home-only header; the catalog header is reviewed in its own task.
class HomeContent extends StatelessWidget {
  const HomeContent({super.key, this.copyrightYear});
  final int? copyrightYear;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const ApiBanners(),
      CustomerScope.of(context).repository is MockLenlabRepository
          ? const HomeCategories()
          : CatalogProducts(
              builder: (context, products) => ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    ...ScrollConfiguration.of(context).dragDevices,
                    PointerDeviceKind.mouse,
                  },
                ),
                child: SingleChildScrollView(
                  key: const ValueKey('home-api-categories'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    spacing: 8,
                    children: [
                      for (final name
                          in products
                              .map((p) => p.category)
                              .where((s) => s.isNotEmpty)
                              .toSet())
                        ActionChip(
                          label: Text(name),
                          onPressed: () => Navigator.pushNamed(
                            context,
                            '/products',
                            arguments: name,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            const HomeSectionHeading('Sản phẩm nổi bật', route: '/products'),
            const SizedBox(height: 4),
            CatalogProducts(
              builder: (context, products) => LayoutBuilder(
                builder: (context, available) => Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final item
                        in CustomerScope.of(context).repository
                                is MockLenlabRepository
                            ? homeFeaturedItems
                            : products
                                  .take(4)
                                  .map((p) => HomeFeaturedItem(p.id)))
                      if (purchasableProduct(products, item.productId)
                          case final product?)
                        SizedBox(
                          width: ((available.maxWidth - 16) / 2).clamp(
                            0.0,
                            double.infinity,
                          ),
                          child: HomeFeaturedCard(item: item, product: product),
                        ),
                  ],
                ),
              ),
            ),
            if (CustomerScope.of(context).repository
                is MockLenlabRepository) ...[
              const SizedBox(height: 10.16),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: HomeCampaign(),
              ),
            ],
            const SizedBox(height: 15.25),
          ],
        ),
      ),
      HomeFooter(copyrightYear: copyrightYear),
    ],
  );
}
