import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/sms/sms_provider.dart';

class SmsComposeSheet extends ConsumerStatefulWidget {
  final String? initialRecipient;
  const SmsComposeSheet({super.key, this.initialRecipient});

  @override
  ConsumerState<SmsComposeSheet> createState() => _SmsComposeSheetState();
}

class _SmsComposeSheetState extends ConsumerState<SmsComposeSheet> {
  final TextEditingController _recipientsController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialRecipient != null) {
      _recipientsController.text = widget.initialRecipient!;
    }
  }

  @override
  void dispose() {
    _recipientsController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _handleSend() async {
    final text = _messageController.text.trim();
    final rawRecipients = _recipientsController.text.trim();
    if (text.isEmpty || rawRecipients.isEmpty) return;

    final recipients = rawRecipients
        .split(RegExp(r'[,;\s]+'))
        .where((r) => r.isNotEmpty)
        .toList();

    setState(() => _isSending = true);

    try {
      if (recipients.length == 1) {
        await ref.read(smsInboxProvider.notifier).sendSms(
              recipient: recipients.first,
              message: text,
            );
      } else {
        await ref.read(smsInboxProvider.notifier).sendGroupSms(
              recipients: recipients,
              message: text,
            );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              recipients.length > 1
                  ? 'Group SMS sent to ${recipients.length} recipients!'
                  : 'SMS sent successfully!',
            ),
            backgroundColor: context.colors.emerald,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send SMS: $e'),
            backgroundColor: context.colors.crimson,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'New SMS Text',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.colors.textPrimary,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _recipientsController,
            decoration: InputDecoration(
              labelText: 'Recipient(s) (comma-separated for Group SMS)',
              labelStyle: TextStyle(color: context.colors.textMuted, fontSize: 13),
              prefixIcon: const Icon(Icons.people_outline, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _messageController,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Message text...',
              labelStyle: TextStyle(color: context.colors.textMuted, fontSize: 13),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSending ? null : _handleSend,
              icon: _isSending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(_isSending ? 'Sending...' : 'Send SMS'),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.questBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

