import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../app/customer_scope.dart';
import '../../../../shared/data/customer_api.dart';
import 'home_hero.dart';

class ApiBanners extends StatefulWidget {
  const ApiBanners({super.key, this.loadBanners});

  final Future<List<dynamic>> Function()? loadBanners;
  @override
  ApiBannersState createState() => ApiBannersState();
}

class ApiBannersState extends State<ApiBanners> {
  Future<List<dynamic>>? request;
  LenlabStore? previousStore;
  CustomerSessionStamp? session;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    final previous = session;
    if (identical(store, previousStore) &&
        previous != null &&
        store.isCurrentSession(previous)) {
      return;
    }
    previousStore = store;
    session = store.captureSession();
    request =
        widget.loadBanners?.call() ??
        (store.repository is MockLenlabRepository
            ? null
            : CustomerApi(store)
                  .request('/content/banners', authenticated: false)
                  .then((result) => result as List<dynamic>));
  }

  Future<void> reload() async {
    final store = CustomerScope.of(context);
    final next =
        widget.loadBanners?.call() ??
        (store.repository is MockLenlabRepository
            ? Future<List<dynamic>>.value([])
            : CustomerApi(store)
                  .request('/content/banners', authenticated: false)
                  .then((value) => value as List<dynamic>));
    setState(() {
      request = next;
    });
    await next;
  }

  static String? _destination(Object? value) => switch (value) {
    '/products' || '/vouchers' || '/chat' => value as String,
    _ => null,
  };

  static bool _hasImage(Map<String, dynamic> row) {
    final value = row['image'];
    final uri = value is String ? Uri.tryParse(value) : null;
    return uri != null &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        (uri.scheme == 'https' ||
            (uri.scheme == 'http' &&
                (uri.host == 'localhost' || uri.host == '127.0.0.1')));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
    future: request,
    builder: (context, snapshot) {
      final rows = snapshot.connectionState == ConnectionState.done
          ? snapshot.data
          : null;
      final banners = (rows ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .where(_hasImage)
          .toList();
      HomeHero hero(int index) {
        final row = banners[index];
        return HomeHero(
          imageUrl: row['image'] as String,
          imageLabel: row['title'] as String?,
          link: _destination(row['link']),
          showDefaultLink: false,
          linkBottomInset: banners.length > 1 ? 48 : 16.5,
        );
      }

      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 20.35, 16, 10.17),
        child:
            request != null && snapshot.connectionState != ConnectionState.done
            ? const AspectRatio(
                aspectRatio: HomeHero.aspectRatio,
                child: ColoredBox(
                  color: P2.rose,
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            : snapshot.hasError
            ? EmptyPanel(
                'Không thể tải banner',
                action: P2Button(
                  'Thử lại',
                  onPressed: () => setState(() {
                    request =
                        widget.loadBanners?.call() ??
                        CustomerApi(CustomerScope.of(context))
                            .request('/content/banners', authenticated: false)
                            .then((result) => result as List<dynamic>);
                  }),
                ),
              )
            : banners.isEmpty
            ? (request == null ? const HomeHero() : const SizedBox.shrink())
            : banners.length == 1
            ? hero(0)
            : _BannerPager(
                key: ObjectKey(request),
                count: banners.length,
                hero: hero,
              ),
      );
    },
  );
}

class _BannerPager extends StatefulWidget {
  const _BannerPager({super.key, required this.count, required this.hero});
  final int count;
  final HomeHero Function(int) hero;
  @override
  State<_BannerPager> createState() => _BannerPagerState();
}

class _BannerPagerState extends State<_BannerPager> {
  final controller = PageController(initialPage: 1, keepPage: false);
  Timer? nextSlide;
  int pageIndex = 1;

  void preloadNext() {
    final url = widget.hero(pageIndex % widget.count).imageUrl;
    if (url != null) {
      unawaited(
        precacheImage(HomeHero.networkImage(url), context, onError: (_, _) {}),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    preloadNext();
  }

  @override
  void initState() {
    super.initState();
    scheduleNextSlide();
  }

  void scheduleNextSlide() {
    nextSlide?.cancel();
    nextSlide = Timer(const Duration(seconds: 5), () {
      if (!controller.hasClients ||
          ModalRoute.of(context)?.isCurrent == false) {
        scheduleNextSlide();
        return;
      }
      final nextPage = pageIndex + 1;
      if (MediaQuery.disableAnimationsOf(context)) {
        controller.jumpToPage(nextPage);
        return;
      }
      controller.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void finishScroll() {
    scheduleNextSlide();
    final edge = pageIndex;
    if (edge != 0 && edge != widget.count + 1) return;

    // Swap the edge copy for the identical real page after the slide settles.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients || controller.page != edge) return;
      controller.jumpToPage(edge == 0 ? widget.count : 1);
    });
  }

  @override
  void dispose() {
    nextSlide?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: HomeHero.aspectRatio,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.depth == 0) {
                  if (notification is ScrollStartNotification)
                    nextSlide?.cancel();
                  if (notification is ScrollEndNotification) finishScroll();
                }
                return false;
              },
              child: PageView.builder(
                controller: controller,
                scrollBehavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    ...ScrollConfiguration.of(context).dragDevices,
                    PointerDeviceKind.mouse,
                  },
                ),
                itemCount: widget.count + 2,
                onPageChanged: (value) {
                  setState(() => pageIndex = value);
                  preloadNext();
                },
                itemBuilder: (_, i) => widget.hero((i - 1) % widget.count),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x66000000)],
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var index = 0; index < widget.count; index++)
                    Semantics(
                      label:
                          'Banner ' +
                          (index + 1).toString() +
                          ' trên ' +
                          widget.count.toString(),
                      selected: (pageIndex - 1) % widget.count == index,
                      child: Tooltip(
                        message: 'Xem banner ' + (index + 1).toString(),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            controller.animateToPage(
                              index + 1,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            );
                            scheduleNextSlide();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 18,
                            ),
                            child: AnimatedContainer(
                              key: ValueKey('banner-dot-$index'),
                              duration: const Duration(milliseconds: 180),
                              width: (pageIndex - 1) % widget.count == index
                                  ? 18
                                  : 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: (pageIndex - 1) % widget.count == index
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: .5),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
