import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/billora_palette.dart';
import '../../../../app/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/glass/glass_surface.dart';
import '../../domain/customer.dart';

/// One customer row: avatar, name, phone and due. Used by the khata list
/// and the checkout customer picker.
class CustomerTile extends StatelessWidget {
  const CustomerTile(
      {super.key, required this.customer, this.onTap, this.trailing});

  final Customer customer;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dueLabel =
        customer.hasDue ? 'owes ${formatRupees(customer.due)}' : 'no dues';
    return GlassCard(
      onTap: onTap,
      padding:
          const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
      semanticLabel: '${customer.fullName}, $dueLabel',
      child: Row(
        children: [
          CustomerAvatar(customer: customer),
          const SizedBox(width: Space.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(customer.fullName,
                    style: context.text.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                if (customer.phone.isNotEmpty) ...[
                  const SizedBox(height: Space.xxs),
                  Text(customer.phone, style: context.text.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: Space.s),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                customer.hasDue ? formatRupees(customer.due) : 'Settled',
                style: context.text.titleMedium?.money
                    .copyWith(color: customer.hasDue ? p.coral : p.emerald),
              ),
              Text(customer.hasDue ? 'due' : 'all clear',
                  style: context.text.labelSmall),
            ],
          ),
          if (trailing != null) ...[const SizedBox(width: Space.xs), trailing!],
        ],
      ),
    );
  }
}

/// Initials on a gradient whose colour encodes due status, so the list can
/// be scanned by colour before reading a single number.
class CustomerAvatar extends StatelessWidget {
  const CustomerAvatar({super.key, required this.customer, this.size = 44});

  final Customer customer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final colors = customer.hasDue ? [p.coral, p.amber] : [p.emerald, p.cyan];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors),
        ),
        child: Text(
          customer.initials,
          style: context.text.titleSmall
              ?.copyWith(color: Colors.white, fontSize: size * 0.36),
        ),
      ),
    );
  }
}
