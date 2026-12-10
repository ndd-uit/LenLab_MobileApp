import 'package:flutter/material.dart';

import '../../../app/customer_scope.dart';
import '../../../app/navigation.dart';
import '../../../app/auth_return_intent.dart';
import '../data/favorites_source.dart';

import 'package:lenlab_shared/lenlab_shared.dart';

import '../../products/presentation/detail_styles.dart';

class FavoriteButton extends StatefulWidget {
  const FavoriteButton({super.key, required this.productId, this.source});
  final String productId;
  final FavoritesSource? source;
  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  int generation = -1;
  bool busy = false;
  bool ready = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    if (generation != store.sessionGeneration) {
      generation = store.sessionGeneration;
      ready = false;
      busy = false;
      if (store.signedIn) initialize();
    }
  }

  Future<void> initialize() async {
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    try {
      await (widget.source ?? FavoritesSource.of(store)).load();
      if (mounted && store.isCurrentSession(actor))
        setState(() => ready = true);
    } catch (_) {
      /* The action offers a retry without hiding the product. */
    }
  }

  Future<void> press() async {
    final store = CustomerScope.of(context);
    if (!store.signedIn) {
      go(
        context,
        '/login',
        AuthReturnIntent.forRoute(store, '/product', widget.productId),
      );
      return;
    }
    if (busy) return;
    final actor = store.captureSession();
    setState(() => busy = true);
    try {
      final source = widget.source ?? FavoritesSource.of(store);
      await source.load();
      store.requireSession(actor);
      await source.setSaved(
        widget.productId,
        !store.favorites.contains(widget.productId),
      );
      if (mounted && store.isCurrentSession(actor))
        setState(() => ready = true);
    } catch (e) {
      if (mounted && store.isCurrentSession(actor)) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted && store.isCurrentSession(actor))
        setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected =
        ready && CustomerScope.of(context).favorites.contains(widget.productId);
    return Semantics(
      container: true,
      toggled: selected,
      child: IconButton(
        tooltip: selected ? 'Bỏ yêu thích' : 'Yêu thích',
        onPressed: busy ? null : press,
        style: IconButton.styleFrom(
          backgroundColor: P2.rose.withValues(alpha: .9),
          fixedSize: const Size(44, 44),
          side: selected
              ? const BorderSide(color: Colors.white, width: 2)
              : BorderSide.none,
        ),
        icon: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : selected
            ? const Icon(Icons.favorite, color: P2.brown, size: 20)
            : ColorFiltered(
                colorFilter: const ColorFilter.mode(P2.brown, BlendMode.srcIn),
                child: detailAsset('imgContainer1', 20, 18.35),
              ),
      ),
    );
  }
}
