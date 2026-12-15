import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppVersionLabel extends StatefulWidget {
  const AppVersionLabel({
    super.key,
    required this.style,
    this.textAlign,
    this.showBuild = true,
  });
  final bool showBuild;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  State<AppVersionLabel> createState() => _AppVersionLabelState();
}

class _AppVersionLabelState extends State<AppVersionLabel> {
  late final info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo>(
    future: info,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data == null || data.version.isEmpty) return const SizedBox.shrink();
      final build = !widget.showBuild || data.buildNumber.isEmpty
          ? ''
          : ' (Build ${data.buildNumber})';
      return Text(
        'Phiên bản ${data.version}$build',
        style: widget.style,
        textAlign: widget.textAlign,
      );
    },
  );
}
