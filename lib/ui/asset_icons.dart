import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'widgets.dart';

enum BrandGlyph {
  chatgpt,
  gemini,
  claude,
  deepseek,
  chinaUnicom,
  chinaMobile,
  chinaTelecom,
  bilibili,
  netflix,
  youtube,
  spotify,
  cloudflare,
}

class AssetIconPreset {
  const AssetIconPreset({
    required this.key,
    required this.label,
    required this.group,
    required this.background,
    required this.foreground,
    required this.keywords,
    this.glyph,
    this.icon,
    this.monogram,
  });

  final String key;
  final String label;
  final String group;
  final Color background;
  final Color foreground;
  final List<String> keywords;
  final BrandGlyph? glyph;
  final IconData? icon;
  final String? monogram;
}

const assetIconGroups = ['AI', '通信', '影音/网盘', '云/开发', '生活/通用'];

const assetIconPresets = <AssetIconPreset>[
  // AI
  AssetIconPreset(
    key: 'chatgpt',
    label: 'ChatGPT',
    group: 'AI',
    background: Color(0xFF10A37F),
    foreground: Colors.white,
    keywords: ['gpt', 'chatgpt', 'openai', 'plus', 'codex'],
    glyph: BrandGlyph.chatgpt,
  ),
  AssetIconPreset(
    key: 'gemini',
    label: 'Gemini',
    group: 'AI',
    background: Color(0xFF2563EB),
    foreground: Colors.white,
    keywords: ['gemini', 'google ai', 'bard'],
    glyph: BrandGlyph.gemini,
  ),
  AssetIconPreset(
    key: 'claude',
    label: 'Claude',
    group: 'AI',
    background: Color(0xFFD97757),
    foreground: Colors.white,
    keywords: ['claude', 'anthropic', 'sonnet', 'opus'],
    glyph: BrandGlyph.claude,
  ),
  AssetIconPreset(
    key: 'deepseek',
    label: 'DeepSeek',
    group: 'AI',
    background: Color(0xFF4D6BFE),
    foreground: Colors.white,
    keywords: ['deepseek', '深度求索'],
    glyph: BrandGlyph.deepseek,
  ),
  AssetIconPreset(
    key: 'copilot',
    label: 'Copilot / GitHub',
    group: 'AI',
    background: Color(0xFF1F2328),
    foreground: Colors.white,
    keywords: ['copilot', 'github'],
    icon: Icons.terminal_rounded,
  ),
  AssetIconPreset(
    key: 'cursor',
    label: 'Cursor',
    group: 'AI',
    background: Color(0xFF3730A3),
    foreground: Colors.white,
    keywords: ['cursor', 'ide'],
    icon: Icons.code_rounded,
  ),
  AssetIconPreset(
    key: 'midjourney',
    label: 'Midjourney',
    group: 'AI',
    background: Color(0xFF7C3AED),
    foreground: Colors.white,
    keywords: ['midjourney', 'mj', '绘图'],
    icon: Icons.brush_outlined,
  ),
  AssetIconPreset(
    key: 'ai_generic',
    label: '通用 AI',
    group: 'AI',
    background: Color(0xFF6D28D9),
    foreground: Colors.white,
    keywords: ['ai', '大模型', 'llm', 'api', 'grok', 'kimi', 'qwen', '通义', '豆包'],
    icon: Icons.auto_awesome,
  ),

  // 通信
  AssetIconPreset(
    key: 'china_unicom',
    label: '中国联通',
    group: '通信',
    background: Color(0xFFE60012),
    foreground: Colors.white,
    keywords: ['联通', 'unicom', '中国联通'],
    glyph: BrandGlyph.chinaUnicom,
  ),
  AssetIconPreset(
    key: 'china_mobile',
    label: '中国移动',
    group: '通信',
    background: Color(0xFF0085D0),
    foreground: Colors.white,
    keywords: ['移动', 'cmcc', '中国移动'],
    glyph: BrandGlyph.chinaMobile,
  ),
  AssetIconPreset(
    key: 'china_telecom',
    label: '中国电信',
    group: '通信',
    background: Color(0xFF0052A1),
    foreground: Colors.white,
    keywords: ['电信', 'telecom', '中国电信'],
    glyph: BrandGlyph.chinaTelecom,
  ),
  AssetIconPreset(
    key: 'china_broadnet',
    label: '中国广电',
    group: '通信',
    background: Color(0xFFE85A1B),
    foreground: Colors.white,
    keywords: ['广电', 'cbn', '中国广电'],
    monogram: '广电',
  ),
  AssetIconPreset(
    key: 'broadband',
    label: '宽带 / Wi-Fi',
    group: '通信',
    background: Color(0xFF0284C7),
    foreground: Colors.white,
    keywords: ['宽带', '光纤', 'wifi', '网络'],
    icon: Icons.wifi_rounded,
  ),
  AssetIconPreset(
    key: 'sim_card',
    label: '手机卡 / 套餐',
    group: '通信',
    background: Color(0xFF0F766E),
    foreground: Colors.white,
    keywords: ['手机', '话费', '套餐', 'sim', '流量', 'esim'],
    icon: Icons.sim_card_outlined,
  ),

  // 影音/网盘
  AssetIconPreset(
    key: 'iqiyi',
    label: '爱奇艺',
    group: '影音/网盘',
    background: Color(0xFF00BE06),
    foreground: Colors.white,
    keywords: ['爱奇艺', 'iqiyi', '奇艺'],
    monogram: 'iQ',
  ),
  AssetIconPreset(
    key: 'tencent_video',
    label: '腾讯视频',
    group: '影音/网盘',
    background: Color(0xFFFF6A00),
    foreground: Colors.white,
    keywords: ['腾讯视频', 'tencent video'],
    icon: Icons.play_circle_filled_rounded,
  ),
  AssetIconPreset(
    key: 'bilibili',
    label: '哔哩哔哩',
    group: '影音/网盘',
    background: Color(0xFFFB7299),
    foreground: Colors.white,
    keywords: ['b站', 'bilibili', '哔哩哔哩', '大会员'],
    glyph: BrandGlyph.bilibili,
  ),
  AssetIconPreset(
    key: 'youku',
    label: '优酷 / 芒果',
    group: '影音/网盘',
    background: Color(0xFF00A0E9),
    foreground: Colors.white,
    keywords: ['优酷', 'youku', '芒果'],
    icon: Icons.smart_display_outlined,
  ),
  AssetIconPreset(
    key: 'netflix',
    label: 'Netflix',
    group: '影音/网盘',
    background: Color(0xFFE50914),
    foreground: Colors.white,
    keywords: ['netflix', '奈飞', 'nf'],
    glyph: BrandGlyph.netflix,
  ),
  AssetIconPreset(
    key: 'youtube',
    label: 'YouTube',
    group: '影音/网盘',
    background: Color(0xFFFF0000),
    foreground: Colors.white,
    keywords: ['youtube', 'yt', '油管'],
    glyph: BrandGlyph.youtube,
  ),
  AssetIconPreset(
    key: 'spotify',
    label: 'Spotify',
    group: '影音/网盘',
    background: Color(0xFF1DB954),
    foreground: Colors.white,
    keywords: ['spotify', '声田'],
    glyph: BrandGlyph.spotify,
  ),
  AssetIconPreset(
    key: 'music',
    label: '音乐会员',
    group: '影音/网盘',
    background: Color(0xFFE11D48),
    foreground: Colors.white,
    keywords: ['音乐', '网易云', 'qq音乐', 'apple music', 'music'],
    icon: Icons.music_note_rounded,
  ),
  AssetIconPreset(
    key: 'baidu_pan',
    label: '百度网盘',
    group: '影音/网盘',
    background: Color(0xFF06A7FF),
    foreground: Colors.white,
    keywords: ['百度网盘', 'baidu', '度盘'],
    icon: Icons.cloud_done_outlined,
  ),
  AssetIconPreset(
    key: 'aliyun_pan',
    label: '阿里云盘',
    group: '影音/网盘',
    background: Color(0xFF637DFF),
    foreground: Colors.white,
    keywords: ['阿里云盘', '夸克', '网盘', '115', 'pikpak'],
    icon: Icons.cloud_queue_rounded,
  ),
  AssetIconPreset(
    key: 'icloud',
    label: 'iCloud',
    group: '影音/网盘',
    background: Color(0xFF007AFF),
    foreground: Colors.white,
    keywords: ['icloud', 'apple one', '苹果'],
    icon: Icons.cloud_outlined,
  ),
  AssetIconPreset(
    key: 'onedrive',
    label: 'OneDrive / 365',
    group: '影音/网盘',
    background: Color(0xFF0078D4),
    foreground: Colors.white,
    keywords: ['onedrive', 'office', 'microsoft 365', '微软'],
    icon: Icons.filter_drama_outlined,
  ),
  AssetIconPreset(
    key: 'qq_svip',
    label: 'QQ / SVIP',
    group: '影音/网盘',
    background: Color(0xFFF59E0B),
    foreground: Colors.white,
    keywords: ['svip', 'qq', '超级会员', '会员'],
    icon: Icons.workspace_premium_outlined,
  ),

  // 云/开发
  AssetIconPreset(
    key: 'vps',
    label: 'VPS / 云服务器',
    group: '云/开发',
    background: Color(0xFF0F766E),
    foreground: Colors.white,
    keywords: [
      'vps',
      '服务器',
      '云主机',
      'ecs',
      'server',
      'aws',
      'azure',
      'gcp',
      '阿里云',
      '腾讯云',
      'vultr',
      'do',
      'racknerd',
      '搬瓦工',
    ],
    icon: Icons.dns_rounded,
  ),
  AssetIconPreset(
    key: 'domain',
    label: '域名',
    group: '云/开发',
    background: Color(0xFF0369A1),
    foreground: Colors.white,
    keywords: [
      '域名',
      'domain',
      'namesilo',
      'namecheap',
      'porkbun',
      '.com',
      '.cn',
      '.dev',
    ],
    icon: Icons.language_rounded,
  ),
  AssetIconPreset(
    key: 'cloudflare',
    label: 'Cloudflare',
    group: '云/开发',
    background: Color(0xFFF38020),
    foreground: Colors.white,
    keywords: ['cloudflare', 'cf', 'cdn'],
    glyph: BrandGlyph.cloudflare,
  ),
  AssetIconPreset(
    key: 'nas',
    label: 'NAS / 存储',
    group: '云/开发',
    background: Color(0xFF475569),
    foreground: Colors.white,
    keywords: ['nas', '群晖', '威联通', '存储', '对象存储', 'oss', 's3'],
    icon: Icons.storage_rounded,
  ),
  AssetIconPreset(
    key: 'vpn',
    label: '网络节点 / 安全',
    group: '云/开发',
    background: Color(0xFF1E293B),
    foreground: Colors.white,
    keywords: ['机场', '节点', '代理', 'vpn', '梯子', '1password', 'bitwarden'],
    icon: Icons.shield_outlined,
  ),
  AssetIconPreset(
    key: 'software',
    label: '软件授权',
    group: '云/开发',
    background: Color(0xFF4F46E5),
    foreground: Colors.white,
    keywords: [
      '软件',
      'app',
      'license',
      'jetbrains',
      'adobe',
      'notion',
      'setapp',
    ],
    icon: Icons.apps_rounded,
  ),

  // 生活/通用
  AssetIconPreset(
    key: 'water',
    label: '水费',
    group: '生活/通用',
    background: Color(0xFF0EA5E9),
    foreground: Colors.white,
    keywords: ['水费', '自来水', '水电'],
    icon: Icons.water_drop_outlined,
  ),
  AssetIconPreset(
    key: 'electricity',
    label: '电费',
    group: '生活/通用',
    background: Color(0xFFF59E0B),
    foreground: Colors.white,
    keywords: ['电费', '供电', '国家电网', '南网'],
    icon: Icons.bolt_rounded,
  ),
  AssetIconPreset(
    key: 'gas',
    label: '燃气 / 暖气',
    group: '生活/通用',
    background: Color(0xFFEA580C),
    foreground: Colors.white,
    keywords: ['燃气', '煤气', '天然气', '暖气', '供暖'],
    icon: Icons.local_fire_department_outlined,
  ),
  AssetIconPreset(
    key: 'property',
    label: '房租 / 物业',
    group: '生活/通用',
    background: Color(0xFF8D6E63),
    foreground: Colors.white,
    keywords: ['房租', '租房', '物业', '公寓'],
    icon: Icons.home_outlined,
  ),
  AssetIconPreset(
    key: 'mortgage',
    label: '房贷',
    group: '生活/通用',
    background: Color(0xFF795548),
    foreground: Colors.white,
    keywords: ['房贷', '按揭', '公积金'],
    icon: Icons.apartment_rounded,
  ),
  AssetIconPreset(
    key: 'car',
    label: '车贷 / 停车',
    group: '生活/通用',
    background: Color(0xFF334155),
    foreground: Colors.white,
    keywords: ['车贷', '停车', '车位', '车险', '汽车', '加油', '充电'],
    icon: Icons.directions_car_outlined,
  ),
  AssetIconPreset(
    key: 'insurance',
    label: '保险 / 医疗',
    group: '生活/通用',
    background: Color(0xFF059669),
    foreground: Colors.white,
    keywords: ['保险', '医保', '社保', '重疾', '医疗'],
    icon: Icons.health_and_safety_outlined,
  ),
  AssetIconPreset(
    key: 'fitness',
    label: '健身 / 运动',
    group: '生活/通用',
    background: Color(0xFFDC2626),
    foreground: Colors.white,
    keywords: ['健身', 'keep', '瑜伽', '游泳', '运动'],
    icon: Icons.fitness_center_rounded,
  ),
  AssetIconPreset(
    key: 'shopping',
    label: '电商会员',
    group: '生活/通用',
    background: Color(0xFFF97316),
    foreground: Colors.white,
    keywords: ['88vip', 'plus', '京东', '淘宝', '山姆', '美团', '饿了么', '快递'],
    icon: Icons.shopping_bag_outlined,
  ),
  AssetIconPreset(
    key: 'finance',
    label: '账单 / 金融',
    group: '生活/通用',
    background: Color(0xFF0D9488),
    foreground: Colors.white,
    keywords: ['年费', '信用卡', '银行', '分期', '账单'],
    icon: Icons.account_balance_wallet_outlined,
  ),
  AssetIconPreset(
    key: 'education',
    label: '学习 / 课程',
    group: '生活/通用',
    background: Color(0xFF2563EB),
    foreground: Colors.white,
    keywords: ['学习', '课程', '得到', '微信读书', '读书', '英语'],
    icon: Icons.school_outlined,
  ),
  AssetIconPreset(
    key: 'general',
    label: '通用图标',
    group: '生活/通用',
    background: Color(0xFF64748B),
    foreground: Colors.white,
    keywords: ['其他', '通用', '服务'],
    icon: Icons.widgets_outlined,
  ),
];

AssetIconPreset? findAssetIcon(String key) {
  if (key.trim().isEmpty) return null;
  for (final preset in assetIconPresets) {
    if (preset.key == key) return preset;
  }
  return null;
}

AssetIconPreset? suggestAssetIcon(String name, {String provider = ''}) {
  final text = '$name $provider'.trim().toLowerCase();
  if (text.isEmpty) return null;
  for (final preset in assetIconPresets) {
    for (final keyword in preset.keywords) {
      if (text.contains(keyword)) return preset;
    }
  }
  return null;
}

class AssetIconWidget extends StatelessWidget {
  const AssetIconWidget({
    super.key,
    required this.iconKey,
    required this.name,
    required this.category,
    this.provider = '',
    this.size = 40,
  });

  final String iconKey;
  final String name;
  final String category;
  final String provider;
  final double size;

  @override
  Widget build(BuildContext context) {
    final preset =
        findAssetIcon(iconKey) ?? suggestAssetIcon(name, provider: provider);
    if (preset == null) {
      return CategoryAvatar(category: category, size: size);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: preset.background,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: _buildGlyph(preset),
    );
  }

  Widget _buildGlyph(AssetIconPreset preset) {
    if (preset.glyph != null) {
      return CustomPaint(
        size: Size.square(size * 0.62),
        painter: _BrandGlyphPainter(preset.glyph!, preset.foreground),
      );
    }
    if (preset.monogram != null) {
      final text = preset.monogram!;
      final fontSize = text.length >= 2 ? size * 0.34 : size * 0.44;
      return Text(
        text,
        style: TextStyle(
          color: preset.foreground,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      );
    }
    return Icon(
      preset.icon ?? Icons.widgets_outlined,
      color: preset.foreground,
      size: size * 0.54,
    );
  }
}

class _BrandGlyphPainter extends CustomPainter {
  const _BrandGlyphPainter(this.glyph, this.color);

  final BrandGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.42;

    switch (glyph) {
      case BrandGlyph.chatgpt:
        // Six interlocking petal loops forming OpenAI-style rosette
        final loopStroke = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.085
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 6; i++) {
          final angle = i * math.pi / 3;
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(angle);
          final rect = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(0, -r * 0.34),
              width: r * 0.72,
              height: r * 0.96,
            ),
            Radius.circular(r * 0.36),
          );
          canvas.drawRRect(rect, loopStroke);
          canvas.restore();
        }
      case BrandGlyph.gemini:
        // Four-point sparkle star
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..quadraticBezierTo(c.dx + r * 0.16, c.dy - r * 0.16, c.dx + r, c.dy)
          ..quadraticBezierTo(c.dx + r * 0.16, c.dy + r * 0.16, c.dx, c.dy + r)
          ..quadraticBezierTo(c.dx - r * 0.16, c.dy + r * 0.16, c.dx - r, c.dy)
          ..quadraticBezierTo(c.dx - r * 0.16, c.dy - r * 0.16, c.dx, c.dy - r)
          ..close();
        canvas.drawPath(path, fill);
      case BrandGlyph.claude:
        // Radiating sunburst spokes
        final rayPaint = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.1
          ..strokeCap = StrokeCap.round;
        const count = 10;
        for (var i = 0; i < count; i++) {
          final a = i * (2 * math.pi / count);
          final inner = Offset(
            c.dx + math.cos(a) * r * 0.22,
            c.dy + math.sin(a) * r * 0.22,
          );
          final outerLen = i.isEven ? r : r * 0.78;
          final outer = Offset(
            c.dx + math.cos(a) * outerLen,
            c.dy + math.sin(a) * outerLen,
          );
          canvas.drawLine(inner, outer, rayPaint);
        }
      case BrandGlyph.deepseek:
        // Minimalist stylized whale / wave emblem
        final body = Path()
          ..moveTo(c.dx - r * 0.95, c.dy + r * 0.15)
          ..quadraticBezierTo(
            c.dx - r * 0.25,
            c.dy - r * 0.85,
            c.dx + r * 0.55,
            c.dy - r * 0.35,
          )
          ..quadraticBezierTo(
            c.dx + r * 0.95,
            c.dy - r * 0.1,
            c.dx + r * 0.85,
            c.dy + r * 0.35,
          )
          ..quadraticBezierTo(
            c.dx + r * 0.1,
            c.dy + r * 0.75,
            c.dx - r * 0.6,
            c.dy + r * 0.35,
          )
          ..close();
        canvas.drawPath(body, fill);
        final spout = Path()
          ..moveTo(c.dx - r * 0.1, c.dy - r * 0.45)
          ..quadraticBezierTo(
            c.dx - r * 0.25,
            c.dy - r * 0.95,
            c.dx - r * 0.55,
            c.dy - r * 0.8,
          );
        canvas.drawPath(
          spout,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = size.width * 0.08
            ..strokeCap = StrokeCap.round,
        );
      case BrandGlyph.chinaUnicom:
        // Interlocking Chinese knot diamond loops
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(math.pi / 4);
        final outer = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: r * 1.4, height: r * 1.4),
          Radius.circular(r * 0.24),
        );
        canvas.drawRRect(outer, stroke);
        final inner = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: r * 0.65,
            height: r * 0.65,
          ),
          Radius.circular(r * 0.12),
        );
        canvas.drawRRect(inner, stroke);
        canvas.restore();
      case BrandGlyph.chinaMobile:
        // Dual interlocking curved signal arcs
        final topArc = Path()
          ..moveTo(c.dx - r * 0.85, c.dy - r * 0.15)
          ..quadraticBezierTo(
            c.dx,
            c.dy - r * 0.95,
            c.dx + r * 0.85,
            c.dy - r * 0.15,
          );
        final bottomArc = Path()
          ..moveTo(c.dx - r * 0.65, c.dy + r * 0.35)
          ..quadraticBezierTo(
            c.dx,
            c.dy + r * 0.9,
            c.dx + r * 0.85,
            c.dy + r * 0.15,
          );
        canvas.drawPath(topArc, stroke);
        canvas.drawPath(bottomArc, stroke);
      case BrandGlyph.chinaTelecom:
        // Twin orbiting wings around center
        final leftWing = Path()
          ..moveTo(c.dx - r * 0.9, c.dy + r * 0.25)
          ..quadraticBezierTo(
            c.dx - r * 0.3,
            c.dy - r * 0.9,
            c.dx + r * 0.45,
            c.dy - r * 0.4,
          );
        final rightWing = Path()
          ..moveTo(c.dx + r * 0.9, c.dy - r * 0.25)
          ..quadraticBezierTo(
            c.dx + r * 0.3,
            c.dy + r * 0.9,
            c.dx - r * 0.45,
            c.dy + r * 0.4,
          );
        canvas.drawPath(leftWing, stroke);
        canvas.drawPath(rightWing, stroke);
      case BrandGlyph.bilibili:
        // Classic small TV with two antennas
        final tvRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(c.dx, c.dy + r * 0.12),
            width: r * 1.7,
            height: r * 1.2,
          ),
          Radius.circular(r * 0.25),
        );
        canvas.drawRRect(tvRect, stroke);
        canvas.drawLine(
          Offset(c.dx - r * 0.45, c.dy - r * 0.85),
          Offset(c.dx - r * 0.15, c.dy - r * 0.48),
          stroke,
        );
        canvas.drawLine(
          Offset(c.dx + r * 0.45, c.dy - r * 0.85),
          Offset(c.dx + r * 0.15, c.dy - r * 0.48),
          stroke,
        );
        canvas.drawCircle(
          Offset(c.dx - r * 0.35, c.dy + r * 0.12),
          r * 0.1,
          fill,
        );
        canvas.drawCircle(
          Offset(c.dx + r * 0.35, c.dy + r * 0.12),
          r * 0.1,
          fill,
        );
      case BrandGlyph.netflix:
        // Bold ribbon 'N'
        final nStroke = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.16
          ..strokeCap = StrokeCap.butt
          ..strokeJoin = StrokeJoin.bevel;
        final path = Path()
          ..moveTo(c.dx - r * 0.55, c.dy + r * 0.85)
          ..lineTo(c.dx - r * 0.55, c.dy - r * 0.85)
          ..lineTo(c.dx + r * 0.55, c.dy + r * 0.85)
          ..lineTo(c.dx + r * 0.55, c.dy - r * 0.85);
        canvas.drawPath(path, nStroke);
      case BrandGlyph.youtube:
        // Play triangle inside screen
        final play = Path()
          ..moveTo(c.dx - r * 0.32, c.dy - r * 0.48)
          ..lineTo(c.dx + r * 0.58, c.dy)
          ..lineTo(c.dx - r * 0.32, c.dy + r * 0.48)
          ..close();
        canvas.drawPath(play, fill);
      case BrandGlyph.spotify:
        // Three stacked curved sound waves
        for (var i = 0; i < 3; i++) {
          final factor = 1.0 - i * 0.22;
          final yOffset = (i - 1) * r * 0.42;
          final arc = Path()
            ..moveTo(c.dx - r * 0.72 * factor, c.dy + yOffset)
            ..quadraticBezierTo(
              c.dx,
              c.dy + yOffset - r * 0.32 * factor,
              c.dx + r * 0.72 * factor,
              c.dy + yOffset + r * 0.08 * factor,
            );
          canvas.drawPath(arc, stroke);
        }
      case BrandGlyph.cloudflare:
        // Stylized cloud silhouette
        final cloud = Path()
          ..moveTo(c.dx - r * 0.75, c.dy + r * 0.45)
          ..lineTo(c.dx + r * 0.78, c.dy + r * 0.45)
          ..arcToPoint(
            Offset(c.dx + r * 0.65, c.dy - r * 0.05),
            radius: Radius.circular(r * 0.32),
            clockwise: false,
          )
          ..arcToPoint(
            Offset(c.dx - r * 0.2, c.dy - r * 0.42),
            radius: Radius.circular(r * 0.52),
            clockwise: false,
          )
          ..arcToPoint(
            Offset(c.dx - r * 0.75, c.dy + r * 0.45),
            radius: Radius.circular(r * 0.42),
            clockwise: false,
          )
          ..close();
        canvas.drawPath(cloud, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _BrandGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}

Future<String?> showAssetIconPicker(
  BuildContext context, {
  required String currentKey,
  String nameHint = '',
}) => showDialog<String>(
  context: context,
  builder: (_) =>
      _AssetIconPickerDialog(currentKey: currentKey, nameHint: nameHint),
);

class _AssetIconPickerDialog extends StatefulWidget {
  const _AssetIconPickerDialog({
    required this.currentKey,
    required this.nameHint,
  });

  final String currentKey;
  final String nameHint;

  @override
  State<_AssetIconPickerDialog> createState() => _AssetIconPickerDialogState();
}

class _AssetIconPickerDialogState extends State<_AssetIconPickerDialog> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _search.text.trim().toLowerCase();
    final matched = assetIconPresets.where((preset) {
      if (query.isEmpty) return true;
      return preset.label.toLowerCase().contains(query) ||
          preset.group.toLowerCase().contains(query) ||
          preset.keywords.any((k) => k.contains(query));
    }).toList();
    final autoMatched = suggestAssetIcon(widget.nameHint);
    final height = math.min(620.0, MediaQuery.sizeOf(context).height * 0.8);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 600,
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '选择服务图标',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '常用厂家与水电、VPS 等通用场景图标',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: '搜索图标，例如：联通、GPT、DeepSeek、水费、VPS',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空',
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (query.isEmpty) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pop(context, ''),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: widget.currentKey.isEmpty
                                  ? scheme.primary
                                  : scheme.outlineVariant,
                              width: widget.currentKey.isEmpty ? 1.6 : 1,
                            ),
                            color: widget.currentKey.isEmpty
                                ? scheme.primary.withAlpha(16)
                                : null,
                          ),
                          child: Row(
                            children: [
                              AssetIconWidget(
                                iconKey: '',
                                name: widget.nameHint,
                                category: '其他',
                                size: 36,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '自动匹配图标',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      autoMatched == null
                                          ? '根据名称自动识别品牌或分类'
                                          : '当前匹配：${autoMatched.label}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.currentKey.isEmpty)
                                Icon(
                                  Icons.check_circle,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                    if (matched.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            '没有找到匹配的图标，可关闭后使用“自动匹配”或“通用图标”。',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      )
                    else
                      for (final group in assetIconGroups) ...[
                        if (matched.any((p) => p.group == group)) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10, top: 6),
                            child: Text(
                              group,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final preset in matched.where(
                                (p) => p.group == group,
                              ))
                                _IconTile(
                                  preset: preset,
                                  selected: widget.currentKey == preset.key,
                                  onTap: () =>
                                      Navigator.pop(context, preset.key),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                        ],
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AssetIconPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withAlpha(120),
            width: selected ? 1.6 : 1,
          ),
          color: selected ? scheme.primary.withAlpha(16) : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AssetIconWidget(
              iconKey: preset.key,
              name: preset.label,
              category: '其他',
              size: 38,
            ),
            const SizedBox(height: 8),
            Text(
              preset.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
