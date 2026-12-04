import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/data/customer_api.dart';
import 'address_book_source.dart';
import 'address_book_actions.dart';
import 'address_editor_source.dart';

class ApiAddressSource
    implements AddressBookSource, AddressBookActions, AddressEditorSource {
  ApiAddressSource(this.store, {CustomerApi? api})
    : api = api ?? CustomerApi(store);
  final LenlabStore store;
  final CustomerApi api;
  @override
  Future<List<Address>> load() async {
    final data = await api.request('/addresses') as List;
    final addresses = data
        .map(
          (a) => Address(
            id: a['id'] as String,
            ownerId: store.userId,
            name: a['recipient_name'] as String,
            phone: a['phone'] as String,
            city: switch (a['province'] as String) {
              'TP. H? Ch? Minh' => 'TP. Hồ Chí Minh',
              final city => city,
            },
            district: a['district'] as String,
            ward: a['ward'] as String,
            street: a['address_detail'] as String,
            isDefault: a['is_default'] == true,
          ),
        )
        .toList();
    store.addresses
      ..clear()
      ..addAll(addresses);
    return addresses;
  }

  @override
  Future<AddressRegions> loadRegions() async {
    final data = jsonDecode(
      await rootBundle.loadString('assets/address/vietnam-regions.json'),
    ) as Map<String, dynamic>;
    return {
      for (final entry in data.entries)
        entry.key: {'': List<String>.from(entry.value as List)},
    };
  }

  @override
  Future<Address> save(Address address, {Address? replacing}) async {
    final id = replacing?.id;
    final data = await api.request(
      id == null ? '/addresses' : '/addresses/$id',
      method: id == null ? 'POST' : 'PATCH',
      body: {
        'name': address.name,
        'phone': address.phone,
        'city': address.city,
        'district': address.district,
        'ward': address.ward,
        'street': address.street,
        'isDefault': address.isDefault,
      },
    );
    final all = await load();
    final saved = all.firstWhere((a) => a.id == data['id']);
    store.changed();
    return saved;
  }

  @override
  Future<List<Address>> remove(Address address) async {
    await api.request('/addresses/${address.id}', method: 'DELETE');
    final result = await load();
    store.changed();
    return result;
  }

  @override
  Future<List<Address>> setDefault(Address address) async {
    await api.request('/addresses/${address.id}/default', method: 'PATCH');
    final result = await load();
    store.changed();
    return result;
  }
}

class ApiCheckoutAddressSource implements CheckoutAddressSource {
  ApiCheckoutAddressSource(LenlabStore store)
    : source = ApiAddressSource(store);
  final ApiAddressSource source;
  @override
  Future<AddressOptions> load() async {
    final (regions, saved) = await (source.loadRegions(), source.load()).wait;
    return AddressOptions(regions: regions, saved: saved);
  }

  @override
  Future<void> save(Address address, {Address? replacing}) async {
    await source.save(address, replacing: replacing);
  }
}
