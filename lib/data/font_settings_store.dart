import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class FontSettings {
  const FontSettings({
    this.fontFamily = 'Segoe UI Variable',
    this.fontSize = 15,
  });

  final String fontFamily;
  final double fontSize;

  FontSettings copyWith({String? fontFamily, double? fontSize}) {
    return FontSettings(
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
    );
  }

  Map<String, Object> toJson() => {
    'fontFamily': fontFamily,
    'fontSize': fontSize,
  };

  static FontSettings fromJson(Map<String, Object?> json) {
    final fontFamily = json['fontFamily'];
    final fontSize = json['fontSize'];
    if (fontFamily is! String ||
        fontFamily.isEmpty ||
        fontSize is! num ||
        !fontSize.isFinite) {
      throw const FormatException('字体配置格式无效');
    }
    return FontSettings(
      fontFamily: fontFamily,
      fontSize: fontSize.toDouble().clamp(12.0, 22.0),
    );
  }
}

class FontSettingsStore {
  FontSettingsStore(this.filePath);

  final String filePath;

  Future<FontSettings> load() async {
    final file = File(filePath);
    if (!file.existsSync()) {
      return const FontSettings();
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('字体配置格式无效');
      }
      return FontSettings.fromJson(decoded);
    } on Object {
      return const FontSettings();
    }
  }

  Future<void> save(FontSettings settings) async {
    final file = File(filePath);
    file.parent.createSync(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      temporary.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(settings.toJson()),
        flush: true,
      );
      if (file.existsSync()) {
        file.deleteSync();
      }
      temporary.renameSync(file.path);
    } finally {
      if (temporary.existsSync()) {
        temporary.deleteSync();
      }
    }
  }

  static String pathForSupportDirectory(String supportDirectory) =>
      p.join(supportDirectory, 'font-settings.json');
}
