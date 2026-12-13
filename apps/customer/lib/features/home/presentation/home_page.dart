import 'package:flutter/material.dart';

import '../../../shared/widgets/customer_refresh.dart';

import 'package:lenlab_customer/shared/navigation/customer_drawer.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/widgets/catalog_products.dart';

import '../../catalog/presentation/widgets/catalog_grid.dart';
import '../../catalog/presentation/widgets/catalog_product_card.dart';
import 'widgets/home_collections.dart';
import 'widgets/home_extras.dart';
import '../data/home_content.dart';
import 'widgets/home_header.dart';
import 'widgets/api_banners.dart';
import 'widgets/home_categories.dart';
import 'widgets/home_api_categories.dart';
import 'widgets/home_section_heading.dart';
import 'widgets/home_featured_badge.dart';
import 'widgets/home_campaign.dart';
import 'widgets/home_footer.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.copyrightYear});
  final int? copyrightYear;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final offersKey = GlobalKey<HomeOffersState>();
  final bannerKey = GlobalKey<ApiBannersState>();
  final categoriesKey = GlobalKey<HomeApiCategoriesState>();
  final productsKey = GlobalKey<CatalogProductsState>();
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const CustomerDrawer(),
    drawerScrimColor: const Color(0x996E6E6D),
    appBar: const HomeHeader(),
    body: SafeArea(
      top: false,
      child: CustomerRefresh(
        onRefresh: () async {
          await Future.wait([
            if (offersKey.currentState != null)
              offersKey.currentState!.reload(),
            if (bannerKey.currentState != null)
              bannerKey.currentState!.reload(),
            if (categoriesKey.currentState != null)
              categoriesKey.currentState!.reload(),
            if (productsKey.currentState != null)
              productsKey.currentState!.reload(),
          ]);
        },
        child: SingleChildScrollView(
          key: const ValueKey('home-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          child: HomeContent(
            offersKey: offersKey,
            bannerKey: bannerKey,
            categoriesKey: categoriesKey,
            productsKey: productsKey,
            copyrightYear: widget.copyrightYear,
          ),
        ),
      ),
    ),
  );
}

/// Home-only header; the catalog header is reviewed in its own task.
class HomeContent extends StatelessWidget {
  const HomeContent({
    super.key,
    this.copyrightYear,
    this.offersKey,
    this.bannerKey,
    this.categoriesKey,
    this.productsKey,
  });
  final GlobalKey<HomeOffersState>? offersKey;
  final GlobalKey<ApiBannersState>? bannerKey;
  final GlobalKey<HomeApiCategoriesState>? categoriesKey;
  final GlobalKey<CatalogProductsState>? productsKey;
  final int? copyrightYear;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ApiBanners(key: bannerKey),
      CustomerScope.of(context).repository is MockLenlabRepository
          ? const HomeCategories()
          : HomeApiCategories(key: categoriesKey),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            if (CustomerScope.of(context).repository is! MockLenlabRepository)
              HomeOffers(key: offersKey),
            const HomeSectionHeading('Sản phẩm nổi bật', route: '/products'),
            const SizedBox(height: 4),
            CatalogProducts(
              key: productsKey,
              builder: (context, products) =>
                  CustomerScope.of(context).repository is! MockLenlabRepository
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HomeCollections(products: products),
                        HomeRecentProducts(products: products),
                      ],
                    )
                  : CatalogGrid(
                      children: [
                        for (final item in homeFeaturedItems)
                          if (purchasableProduct(products, item.productId)
                              case final product?)
                            CatalogProductCard(
                              key: ValueKey('home-product-${product.id}'),
                              product: product,
                              badge: item.badge == null
                                  ? null
                                  : HomeFeaturedBadge(
                                      label: item.badge!,
                                      sale: item.sale,
                                    ),
                            ),
                      ],
                    ),
            ),
            if (CustomerScope.of(context).repository
                is MockLenlabRepository) ...[
              const SizedBox(height: 10.16),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: HomeCampaign(),
              ),
            ] else
              const HomeAssistant(),
            const SizedBox(height: 15.25),
          ],
        ),
      ),
      HomeFooter(copyrightYear: copyrightYear),
    ],
  );
}
