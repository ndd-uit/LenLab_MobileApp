import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../shared/widgets/admin_list_styles.dart';

export '../../../../shared/layout/admin_styles.dart';

Widget settingsAsset(String alias, double width, double height) =>
    P2Asset.node('2026:6148', alias, width: width, height: height);
const settingsMuted = Color(0xFF6B7280);
const settingsBorder = Color(0xFFF3F4F6);

BoxDecoration settingsSurface() => adminListSurface();
