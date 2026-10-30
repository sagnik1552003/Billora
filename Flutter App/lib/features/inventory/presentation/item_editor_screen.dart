import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/glass/ambient_background.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../../../core/widgets/glass/glass_surface.dart';
import '../../../core/widgets/state_views.dart';
import '../application/inventory_controller.dart';
import '../domain/inventory_item.dart';

enum _PricingMode { fixed, weight }

/// Create or edit an inventory item. All form state is local: it's
/// discarded on cancel and only becomes app state when saved through
/// [InventoryController].
class ItemEditorScreen extends ConsumerStatefulWidget {
  const ItemEditorScreen({super.key, this.itemId});

  /// Null when creating a new item.
  final String? itemId;

  @override
  ConsumerState<ItemEditorScreen> createState() => _ItemEditorScreenState();
}

class _VariantFields {
  _VariantFields({String grams = '', String price = ''})
      : grams = TextEditingController(text: grams),
        price = TextEditingController(text: price);
  final TextEditingController grams;
  final TextEditingController price;
  final Key key = UniqueKey();

  void dispose() {
    grams.dispose();
    price.dispose();
  }
}

class _ItemEditorScreenState extends ConsumerState<ItemEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final List<_VariantFields> _variants = [];
  _PricingMode _mode = _PricingMode.fixed;
  InventoryItem? _initial;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.itemId != null;

  @override
  void initState() {
    super.initState();
    final items = ref.read(inventoryControllerProvider).valueOrNull ?? const [];
    _initial = items.where((i) => i.id == widget.itemId).firstOrNull;
    final item = _initial;
    if (item != null) {
      _name.text = item.name;
      _description.text = item.description;
      switch (item.pricing) {
        case FixedPrice(:final price):
          _price.text = _plain(price);
        case WeightPricing(:final variants):
          _mode = _PricingMode.weight;
          _variants.addAll(variants.map((v) =>
              _VariantFields(grams: _plain(v.grams), price: _plain(v.price))));
      }
    }
    if (_variants.isEmpty) _variants.add(_VariantFields());
    _name.addListener(_onNameChanged);
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  void _onNameChanged() => setState(() {});

  @override
  void dispose() {
    _name
      ..removeListener(_onNameChanged)
      ..dispose();
    _nameFocus.dispose();
    _description.dispose();
    _price.dispose();
    for (final v in _variants) {
      v.dispose();
    }
    super.dispose();
  }

  InventoryItem _buildItem() => InventoryItem(
        id: _initial?.id,
        name: _name.text.trim(),
        description: _description.text.trim(),
        pricing: _mode == _PricingMode.fixed
            ? FixedPrice(parseAmount(_price.text)!)
            : WeightPricing([
                for (final v in _variants)
                  WeightVariant(
                      grams: double.parse(v.grams.text),
                      price: parseAmount(v.price.text)!),
              ]),
      );

  String? _variantsError() {
    if (_mode != _PricingMode.weight) return null;
    final grams = _variants
        .map((v) => double.tryParse(v.grams.text))
        .whereType<double>()
        .toList();
    if (grams.toSet().length != grams.length) {
      return 'Each pack size can only be listed once.';
    }
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final variantsError = _variantsError();
    setState(() => _error = variantsError);
    if (!_formKey.currentState!.validate() || variantsError != null) return;

    setState(() => _saving = true);
    final controller = ref.read(inventoryControllerProvider.notifier);
    try {
      final item = _buildItem();
      if (_isEditing) {
        await controller.updateItem(item);
      } else {
        await controller.addItem(item);
      }
      if (!mounted) return;
      showAppSnackBar(context, '${item.name} saved');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = messageFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final item = _initial;
    if (item == null) return;
    final confirmed = await confirmAction(
      context: context,
      title: 'Delete ${item.name}?',
      message: 'It will no longer be matched when you scan items.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await ref.read(inventoryControllerProvider.notifier).deleteItem(item);
      navigator.pop();
    } catch (e) {
      if (mounted) showAppSnackBar(context, messageFor(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isEditing && _initial == null) {
      return GlassScaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Item not found',
          message:
              'It may have been deleted on another device. Go back and pull to refresh.',
        ),
      );
    }

    return GlassScaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit item' : 'New item'),
        actions: [
          if (_isEditing)
            IconButton(
                tooltip: 'Delete item',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: _delete),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: Breakpoints.maxContentWidth),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(Space.gutter),
                children: [
                  GlassSurface(
                    padding: const EdgeInsets.all(Space.l),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _NameField(controller: _name, focusNode: _nameFocus),
                        const SizedBox(height: Space.s),
                        _ScannerMatchHint(name: _name.text),
                        const SizedBox(height: Space.l),
                        TextFormField(
                          controller: _description,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                              labelText: 'Description',
                              hintText: 'e.g. Brand, flavour, pack'),
                          validator: (v) =>
                              Validators.required(v, field: 'Description'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.l),
                  GlassSurface(
                    padding: const EdgeInsets.all(Space.l),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Pricing', style: context.text.titleMedium),
                        const SizedBox(height: Space.m),
                        SegmentedButton<_PricingMode>(
                          segments: const [
                            ButtonSegment(
                                value: _PricingMode.fixed,
                                label: Text('Per unit'),
                                icon: Icon(Icons.local_offer_outlined)),
                            ButtonSegment(
                                value: _PricingMode.weight,
                                label: Text('By weight'),
                                icon: Icon(Icons.scale_outlined)),
                          ],
                          selected: {_mode},
                          onSelectionChanged: (s) =>
                              setState(() => _mode = s.first),
                        ),
                        const SizedBox(height: Space.l),
                        if (_mode == _PricingMode.fixed)
                          _MoneyField(
                              controller: _price, label: 'Price per unit')
                        else
                          ..._buildVariantRows(),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: Space.l),
                    Text(_error!,
                        style: context.text.bodyMedium
                            ?.copyWith(color: context.colors.error)),
                  ],
                  const SizedBox(height: Space.xl),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save item'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildVariantRows() => [
        for (final v in _variants)
          Padding(
            key: v.key,
            padding: const EdgeInsets.only(bottom: Space.m),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: v.grams,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d{0,2}'))
                    ],
                    decoration: const InputDecoration(
                        labelText: 'Pack size', suffixText: 'g'),
                    validator: (s) =>
                        Validators.amount(s)?.replaceFirst('Amount', 'Size'),
                  ),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                    child: _MoneyField(controller: v.price, label: 'Price')),
                IconButton(
                  tooltip: 'Remove size',
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                  onPressed: _variants.length == 1
                      ? null
                      : () => setState(() {
                            _variants.remove(v);
                            v.dispose();
                          }),
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _variants.add(_VariantFields())),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add pack size'),
          ),
        ),
      ];
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))
        ],
        decoration: InputDecoration(labelText: label, prefixText: '₹ '),
        validator: Validators.amount,
      );
}

/// Product-name field with suggestions from the detection catalogue.
class _NameField extends ConsumerWidget {
  const _NameField({required this.controller, required this.focusNode});

  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog =
        ref.watch(productCatalogProvider).valueOrNull ?? const <String>[];
    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: focusNode,
      optionsBuilder: (value) {
        final q = normalizeProductName(value.text);
        if (q.isEmpty) return const Iterable.empty();
        return catalog
            .where((name) => normalizeProductName(name).contains(q))
            .take(8);
      },
      fieldViewBuilder: (context, textController, focus, onSubmitted) =>
          TextFormField(
        controller: textController,
        focusNode: focus,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
            labelText: 'Product name', prefixIcon: Icon(Icons.search_rounded)),
        validator: (v) => Validators.required(v, field: 'Product name'),
        onFieldSubmitted: (_) => onSubmitted(),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280, maxWidth: 520),
            child: GlassSurface(
              blur: true,
              borderRadius: BorderRadius.circular(Radii.m),
              child: Material(
                type: MaterialType.transparency,
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: Space.s),
                  shrinkWrap: true,
                  children: [
                    for (final option in options)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.center_focus_strong_outlined,
                            color: context.palette.violet),
                        title: Text(option),
                        onTap: () => onSelected(option),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tells the shopkeeper whether billing will be able to match this item to
/// a detection — previously a silent failure mode.
class _ScannerMatchHint extends ConsumerWidget {
  const _ScannerMatchHint({required this.name});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(productCatalogProvider).valueOrNull;
    final key = normalizeProductName(name);
    if (catalog == null || key.isEmpty) return const SizedBox.shrink();
    final known = catalog.any((c) => normalizeProductName(c) == key);
    final p = context.palette;
    return Row(
      children: [
        Icon(
            known
                ? Icons.center_focus_strong_rounded
                : Icons.info_outline_rounded,
            size: 16,
            color: known ? p.emerald : p.amber),
        const SizedBox(width: Space.s),
        Expanded(
          child: Text(
            known
                ? 'The scanner recognises this product'
                : 'Not in the scanner\'s catalogue — add it to bills manually',
            style: context.text.bodySmall
                ?.copyWith(color: known ? p.emerald : p.amber),
          ),
        ),
      ],
    );
  }
}
