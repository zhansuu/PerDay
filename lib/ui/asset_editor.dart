import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../domain/models.dart';
import 'asset_icons.dart';
import 'editor_widgets.dart';
import 'widgets.dart';

Future<Asset?> showAssetEditor(
  BuildContext context, {
  Asset? initial,
  DateTime? today,
}) => showDialog<Asset>(
  context: context,
  builder: (_) => AssetEditor(initial: initial, today: today),
);

class AssetEditor extends StatefulWidget {
  const AssetEditor({super.key, this.initial, this.today});

  final Asset? initial;
  final DateTime? today;

  @override
  State<AssetEditor> createState() => _AssetEditorState();
}

class _AssetEditorState extends State<AssetEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name,
      _category,
      _purchaseAmount,
      _renewalAmount,
      _provider,
      _url,
      _notes;
  late String _iconKey;
  late String _currency;
  late BillingCycle _cycle;
  late DateTime _startedOn;
  late AssetStatus _status;
  late int _reminderDays;
  bool _renewalEdited = false;

  DateTime get _today => widget.today ?? dayOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    final asset = widget.initial;
    _currency = asset?.currency ?? 'CNY';
    _iconKey = asset?.iconKey ?? '';
    _name = TextEditingController(text: asset?.name ?? '');
    _category = TextEditingController(text: asset?.category ?? '其他');
    _purchaseAmount = TextEditingController(
      text: asset == null
          ? ''
          : moneyInput(asset.purchaseAmountMinor, _currency),
    );
    _renewalAmount = TextEditingController(
      text: asset == null
          ? ''
          : moneyInput(asset.renewalAmountMinor, _currency),
    );
    _provider = TextEditingController(text: asset?.provider ?? '');
    _url = TextEditingController(text: asset?.managementUrl ?? '');
    _notes = TextEditingController(text: asset?.notes ?? '');
    _cycle = asset?.cycle ?? BillingCycle.monthly;
    _startedOn = asset?.startedOn ?? _today;
    _status = asset?.status ?? AssetStatus.active;
    _reminderDays = asset?.reminderDays ?? 3;
    _renewalEdited = asset != null;
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _category,
      _purchaseAmount,
      _renewalAmount,
      _provider,
      _url,
      _notes,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickIcon() async {
    final chosen = await showAssetIconPicker(
      context,
      currentKey: _iconKey,
      nameHint: _name.text.trim(),
    );
    if (chosen != null && mounted) {
      setState(() => _iconKey = chosen);
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final purchase = parseMinor(_purchaseAmount.text, _currency);
    if (purchase == null) return;
    final renewal = _cycle == BillingCycle.once
        ? 0
        : parseMinor(
            _renewalAmount.text.trim().isEmpty
                ? _purchaseAmount.text
                : _renewalAmount.text,
            _currency,
          );
    if (renewal == null) return;

    final previous = widget.initial;
    final pausedOn = _status == AssetStatus.paused
        ? (previous?.pausedOn ?? _today)
        : null;

    final asset = Asset(
      id: previous?.id ?? const Uuid().v4(),
      name: _name.text.trim(),
      category: _category.text.trim(),
      iconKey: _iconKey,
      provider: _provider.text.trim(),
      startedOn: _startedOn,
      cycle: _cycle,
      purchaseAmountMinor: purchase,
      renewalAmountMinor: renewal,
      currency: _currency,
      status: _status,
      pausedOn: pausedOn,
      managementUrl: _url.text.trim(),
      reminderDays: _reminderDays,
      notes: _notes.text.trim(),
      tags: previous?.tags ?? const [],
    );
    Navigator.pop(context, asset);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currencies = {...appCurrencies, _currency}.toList();
    final reminderValues = {0, 1, 3, 7, 14, 30, _reminderDays}.toList()..sort();
    return EditorFrame(
      title: widget.initial == null ? '新增资产' : '编辑资产',
      subtitle: '填写服务名称、开通日期、周期及购买/续费价格',
      icon: Icons.layers_outlined,
      formKey: _formKey,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _pickIcon,
                child: Column(
                  children: [
                    AssetIconWidget(
                      iconKey: _iconKey,
                      name: _name.text.trim(),
                      category: _category.text.trim(),
                      provider: _provider.text.trim(),
                      size: 52,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '更换图标',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextFormField(
                  controller: _name,
                  autofocus: widget.initial == null,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: '服务 / 资产名称',
                    hintText: '例如：ChatGPT、中国联通套餐、水费、VPS',
                  ),
                  maxLength: 120,
                  validator: requiredName,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CategoryField(controller: _category),
          const SizedBox(height: 18),
          ResponsivePair(
            first: DateField(
              label: '开通日期',
              value: _startedOn,
              onChanged: (value) {
                if (value != null) setState(() => _startedOn = value);
              },
            ),
            second: SelectField<BillingCycle>(
              label: '付费周期',
              value: _cycle,
              items: BillingCycle.values
                  .map(
                    (cycle) => DropdownMenuItem(
                      value: cycle,
                      child: Text(cycleLabel(cycle)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _cycle = value);
              },
            ),
          ),
          const SizedBox(height: 18),
          SelectField<String>(
            label: '币种',
            value: _currency,
            items: currencies
                .map(
                  (currency) =>
                      DropdownMenuItem(value: currency, child: Text(currency)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _currency = value);
            },
          ),
          const SizedBox(height: 18),
          ResponsivePair(
            first: TextFormField(
              controller: _purchaseAmount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (value) {
                if (!_renewalEdited && _cycle != BillingCycle.once) {
                  _renewalAmount.text = value;
                }
              },
              decoration: InputDecoration(
                labelText: '购买价格',
                suffixText: _currency,
                hintText: currencyDigits(_currency) == 0
                    ? '例如：1200'
                    : '例如：25.00',
              ),
              validator: (value) => amountValidation(value, _currency),
            ),
            second: _cycle == BillingCycle.once
                ? InputDecorator(
                    decoration: const InputDecoration(labelText: '续费价格'),
                    child: Text(
                      '一次性买断无需续费',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : TextFormField(
                    controller: _renewalAmount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => _renewalEdited = true,
                    decoration: InputDecoration(
                      labelText: '续费价格',
                      suffixText: _currency,
                      hintText: '每期续费金额',
                    ),
                    validator: (value) => amountValidation(value, _currency),
                  ),
          ),
          const SizedBox(height: 10),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('使用中'),
            subtitle: const Text('关闭后视为已暂停，不再计入每日和每月平均成本'),
            value: _status == AssetStatus.active,
            onChanged: (value) => setState(
              () => _status = value ? AssetStatus.active : AssetStatus.paused,
            ),
          ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 14),
          ResponsivePair(
            first: TextFormField(
              controller: _provider,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: '服务商 / 说明',
                hintText: '可选，如 OpenAI、腾讯云',
              ),
              maxLength: 100,
            ),
            second: _cycle == BillingCycle.once
                ? const SizedBox.shrink()
                : SelectField<int>(
                    label: '到期前提醒',
                    value: _reminderDays,
                    items: reminderValues
                        .map(
                          (days) => DropdownMenuItem(
                            value: days,
                            child: Text(days == 0 ? '当天提醒' : '提前 $days 天'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _reminderDays = value);
                    },
                  ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: '管理入口',
              hintText: 'https://example.com（可选）',
              prefixIcon: Icon(Icons.link),
            ),
            maxLength: 1000,
            validator: (value) {
              if (value == null || value.trim().isEmpty) return null;
              final uri = Uri.tryParse(value.trim());
              if (uri == null ||
                  !['https', 'http'].contains(uri.scheme) ||
                  uri.host.isEmpty ||
                  uri.userInfo.isNotEmpty) {
                return '请输入有效的 HTTP 或 HTTPS 地址';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: '备注',
              alignLabelWithHint: true,
              hintText: '套餐内容、账号备注等（可选）',
            ),
          ),
        ],
      ),
    );
  }
}
