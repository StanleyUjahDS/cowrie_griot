import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/services/notification_service.dart';
import '../../../core/ui/widgets/griot_bottom_sheet.dart';
import '../../golds/services/golds_api_service.dart';
import '../models/chat_user.dart';
import 'chatting/tip_sheet.dart';

/// Camp's creator-support chooser. Crypto keeps the existing wallet flow;
/// Golds are internal Griot credits and are settled through the Golds API.
class CampTipSheet extends StatefulWidget {
  final ChatUser recipient;
  final Map<String, dynamic>? metadata;

  const CampTipSheet({super.key, required this.recipient, this.metadata});

  static Future<void> show(
    BuildContext context, {
    required ChatUser recipient,
    Map<String, dynamic>? metadata,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Camp screens can be hosted below the app shell's bottom navigation.
      // Present from the root navigator so the sheet is always layered above
      // that navigation instead of being clipped by the nested scaffold.
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CampTipSheet(recipient: recipient, metadata: metadata),
    );
  }

  @override
  State<CampTipSheet> createState() => _CampTipSheetState();
}

class _CampTipSheetState extends State<CampTipSheet> {
  final _amountController = TextEditingController(text: '25');
  int _balance = 0;
  bool _loadingBalance = true;
  bool _sending = false;
  String _method = 'golds';

  @override
  void initState() {
    super.initState();
    _loadBalance();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadBalance() async {
    try {
      final balance = await context.read<GoldsApiService>().getBalance();
      if (mounted) setState(() => _balance = balance);
    } catch (_) {
      // Keep the chooser usable; the send call will return the authoritative
      // error if the Golds service is unavailable.
    } finally {
      if (mounted) setState(() => _loadingBalance = false);
    }
  }

  Future<void> _sendGolds() async {
    final amount = int.tryParse(_amountController.text.trim()) ?? 0;
    if (amount <= 0) {
      NotificationService.showInfo(
        context,
        'Enter a whole-number Gold amount.',
      );
      return;
    }
    setState(() => _sending = true);
    try {
      final balance = await context.read<GoldsApiService>().tip(
        recipientId: widget.recipient.id,
        amount: amount,
        metadata: widget.metadata,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      NotificationService.showSuccess(
        context,
        'Sent $amount Griot Golds to ${widget.recipient.effectiveDisplayName}. Balance: $balance',
      );
    } catch (error) {
      if (mounted) {
        setState(() => _sending = false);
        NotificationService.showError(
          context,
          error.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  void _openCrypto() {
    Navigator.of(context).pop();
    TipSheet.show(context, recipients: [widget.recipient]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final recipient = widget.recipient.effectiveDisplayName;
    final mediaQuery = MediaQuery.of(context);
    final bottomInset = math.max(
      mediaQuery.viewInsets.bottom,
      mediaQuery.padding.bottom,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: GriotBottomSheet(
        radius: 30,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Support $recipient',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose how you want to tip this Camp creator.',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'golds',
                  label: Text('Griot Golds'),
                  icon: Icon(Icons.auto_awesome_rounded),
                ),
                ButtonSegment(
                  value: 'crypto',
                  label: Text('Crypto'),
                  icon: Icon(Icons.account_balance_wallet_outlined),
                ),
              ],
              selected: {_method},
              onSelectionChanged: (value) =>
                  setState(() => _method = value.first),
            ),
            const SizedBox(height: 16),
            if (_method == 'golds') ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _loadingBalance
                      ? 'Checking Gold balance…'
                      : 'Available: $_balance Golds',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Gold amount',
                  prefixIcon: Icon(Icons.auto_awesome_rounded),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [10, 25, 50, 100, 250]
                    .map(
                      (value) => ActionChip(
                        label: Text('$value'),
                        onPressed: () =>
                            setState(() => _amountController.text = '$value'),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _sending ? null : _sendGolds,
                  icon: const Icon(Icons.card_giftcard_rounded),
                  label: Text(_sending ? 'Sending…' : 'Send Golds'),
                ),
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _openCrypto,
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('Continue with crypto'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
