import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../../../core/widgets/motion.dart';
import '../application/customers_controller.dart';
import '../data/due_reminder_service.dart';
import '../domain/customer.dart';
import 'widgets/customer_tile.dart';

Future<void> showAddCustomerSheet(BuildContext context) => showGlassSheet<void>(
    context: context, builder: (_) => const _AddCustomerForm());

Future<void> showCustomerSheet(BuildContext context, Customer customer) =>
    showGlassSheet<void>(
        context: context, builder: (_) => _CustomerDetails(initial: customer));

final _amountFormatter =
    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'));

// ─── Add customer ───────────────────────────────────────────────────────────

class _AddCustomerForm extends ConsumerStatefulWidget {
  const _AddCustomerForm();

  @override
  ConsumerState<_AddCustomerForm> createState() => _AddCustomerFormState();
}

class _AddCustomerFormState extends ConsumerState<_AddCustomerForm> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _due = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _due]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(customersControllerProvider.notifier).addCustomer(
            Customer(
              firstName: _first.text.trim(),
              surname: _last.text.trim(),
              phone: normalizeIndianMobile(_phone.text)!,
              due: parseAmount(_due.text) ?? 0,
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSnackBar(context, '${_first.text.trim()} added to your khata');
    } catch (e) {
      if (mounted) setState(() => _error = messageFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New customer', style: context.text.headlineSmall),
          const SizedBox(height: Space.l),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _first,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'First name'),
                  validator: (v) => Validators.required(v, field: 'First name'),
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: TextFormField(
                  controller: _last,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Surname'),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.m),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))
            ],
            decoration: const InputDecoration(
                labelText: 'Mobile number', prefixText: '+91 '),
            validator: Validators.indianMobile,
          ),
          const SizedBox(height: Space.m),
          TextFormField(
            controller: _due,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_amountFormatter],
            decoration: const InputDecoration(
                labelText: 'Opening due (optional)', prefixText: '₹ '),
            validator: (v) => (v == null || v.isEmpty)
                ? null
                : Validators.amount(v, allowZero: true),
            onFieldSubmitted: (_) => _saving ? null : _save(),
          ),
          if (_error != null) ...[
            const SizedBox(height: Space.m),
            Text(_error!,
                style: context.text.bodyMedium
                    ?.copyWith(color: context.colors.error)),
          ],
          const SizedBox(height: Space.xl),
          FilledButton(
            onPressed: _saving ? null : _save,
            child:
                _saving ? const _ButtonSpinner() : const Text('Add customer'),
          ),
        ],
      ),
    );
  }
}

// ─── Customer details + actions ─────────────────────────────────────────────

enum _AmountMode { payment, credit }

class _CustomerDetails extends ConsumerStatefulWidget {
  const _CustomerDetails({required this.initial});

  final Customer initial;

  @override
  ConsumerState<_CustomerDetails> createState() => _CustomerDetailsState();
}

class _CustomerDetailsState extends ConsumerState<_CustomerDetails> {
  _AmountMode? _mode;

  @override
  Widget build(BuildContext context) {
    // Watch the live record so the due updates in place after an action.
    final customer = ref.watch(
          customersControllerProvider.select(
            (s) => s.valueOrNull
                ?.where((c) => c.isSameRecord(widget.initial))
                .firstOrNull,
          ),
        ) ??
        widget.initial;
    final p = context.palette;

    return AnimatedSize(
      duration: Motion.medium,
      curve: Motion.emphasized,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CustomerAvatar(customer: customer, size: 52),
              const SizedBox(width: Space.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(customer.fullName, style: context.text.headlineSmall),
                    if (customer.phone.isNotEmpty)
                      Text(customer.phone, style: context.text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xl),
          Text(customer.hasDue ? 'OUTSTANDING' : 'BALANCE',
              style: context.text.labelSmall),
          const SizedBox(height: Space.xs),
          AnimatedAmount(
            amount: customer.due,
            semanticsPrefix: 'Outstanding ',
            style: context.text.displayMedium
                ?.copyWith(color: customer.hasDue ? p.coral : p.emerald),
          ),
          const SizedBox(height: Space.xl),
          if (_mode == null)
            _Actions(
              customer: customer,
              onPayment: () => setState(() => _mode = _AmountMode.payment),
              onCredit: () => setState(() => _mode = _AmountMode.credit),
            )
          else
            _AmountForm(
              key: ValueKey(_mode),
              customer: customer,
              mode: _mode!,
              onDone: () => setState(() => _mode = null),
            ),
        ],
      ),
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions(
      {required this.customer,
      required this.onPayment,
      required this.onCredit});

  final Customer customer;
  final VoidCallback onPayment;
  final VoidCallback onCredit;

  Future<void> _remind(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(dueReminderServiceProvider).send(customer);
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(context, messageFor(e), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: customer.hasDue ? onPayment : null,
          icon: const Icon(Icons.payments_outlined),
          label: const Text('Record payment'),
        ),
        const SizedBox(height: Space.m),
        OutlinedButton.icon(
          onPressed: onCredit,
          icon: const Icon(Icons.add_card_outlined),
          label: const Text('Add to khata'),
        ),
        if (customer.hasDue) ...[
          const SizedBox(height: Space.m),
          OutlinedButton.icon(
            onPressed: () => _remind(context, ref),
            icon: const Icon(Icons.sms_outlined),
            label: const Text('Send SMS reminder'),
          ),
        ],
      ],
    );
  }
}

class _AmountForm extends ConsumerStatefulWidget {
  const _AmountForm(
      {super.key,
      required this.customer,
      required this.mode,
      required this.onDone});

  final Customer customer;
  final _AmountMode mode;
  final VoidCallback onDone;

  @override
  ConsumerState<_AmountForm> createState() => _AmountFormState();
}

class _AmountFormState extends ConsumerState<_AmountForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  bool _saving = false;

  bool get _isPayment => widget.mode == _AmountMode.payment;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = parseAmount(_amount.text)!;
    final controller = ref.read(customersControllerProvider.notifier);
    setState(() => _saving = true);
    try {
      if (_isPayment) {
        await controller.recordPayment(widget.customer, amount);
      } else {
        await controller.addToKhata(widget.customer, amount);
      }
      unawaited(HapticFeedback.mediumImpact());
      if (!mounted) return;
      showAppSnackBar(
        context,
        _isPayment
            ? '${formatRupees(amount)} received from ${widget.customer.firstName}'
            : '${formatRupees(amount)} added to ${widget.customer.firstName}\'s khata',
      );
      widget.onDone();
    } catch (e) {
      if (mounted) showAppSnackBar(context, messageFor(e), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_amountFormatter],
            style: context.text.titleLarge?.money,
            decoration: InputDecoration(
              labelText:
                  _isPayment ? 'Amount received' : 'Amount given on credit',
              prefixText: '₹ ',
            ),
            validator: (v) => Validators.amount(v,
                max: _isPayment ? widget.customer.due : null),
            onFieldSubmitted: (_) => _saving ? null : _submit(),
          ),
          if (_isPayment) ...[
            const SizedBox(height: Space.s),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                label:
                    Text('Full amount · ${formatRupees(widget.customer.due)}'),
                onPressed: () =>
                    _amount.text = widget.customer.due.toStringAsFixed(2),
              ),
            ),
          ],
          const SizedBox(height: Space.l),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                    onPressed: _saving ? null : widget.onDone,
                    child: const Text('Back')),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const _ButtonSpinner()
                      : Text(_isPayment ? 'Save payment' : 'Add credit'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(
            strokeWidth: 2.2, color: context.colors.onPrimary),
      );
}
