import 'dart:async';

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../services/chat_api_service.dart';

class ApprovalDialog extends StatefulWidget {
  const ApprovalDialog({
    super.key,
    required this.propose,
    required this.decide,
  });
  final Future<ApprovalReview> Function() propose;
  final Future<ApprovalReview> Function(ApprovalReview, bool) decide;

  @override
  State<ApprovalDialog> createState() => _ApprovalDialogState();
}

class _ApprovalDialogState extends State<ApprovalDialog> {
  ApprovalReview? _review;
  bool _loading = true;
  String? _error;
  bool _decisionUnavailable = false;
  Timer? _timer;

  bool get _expired =>
      _review != null && !_review!.expiresAt.isAfter(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _review?.status == 'pending') setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final review = await widget.propose();
      if (mounted) setState(() => _review = review);
    } on ChatRequestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Approbation indisponible.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decide(bool approve) async {
    final review = _review;
    if (_loading ||
        _expired ||
        _decisionUnavailable ||
        review?.status != 'pending') {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.decide(review!, approve);
      if (mounted) setState(() => _review = result);
    } on ChatRequestException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          // A lost response may have consumed the single-use approval.
          _decisionUnavailable = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Résultat de la décision inconnu.';
          _decisionUnavailable = true;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = _review;
    final pending = review?.status == 'pending';
    final status = pending && _expired ? 'expired' : review?.status;
    final canDecide =
        pending && !_expired && !_loading && !_decisionUnavailable;
    return PopScope(
      canPop: !_loading,
      child: AlertDialog(
        title: const Text('Approbation humaine (simulation)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (review != null) ...[
              Text(review.description),
              const SizedBox(height: 12),
              Text(switch (status) {
                'pending' => 'En attente de votre décision',
                'approved' =>
                  review.simulated
                      ? 'Approuvée — simulation effectuée'
                      : 'Approuvée',
                'rejected' => 'Refusée',
                'expired' => 'Approbation expirée',
                _ => '',
              }),
              if (pending && !_expired)
                Text(
                  'Expire dans ${review.expiresAt.difference(DateTime.now()).inSeconds.clamp(0, 900)} s',
                ),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        actions: [
          if (pending) ...[
            TextButton(
              onPressed: canDecide ? () => _decide(false) : null,
              child: const Text('Refuser'),
            ),
            FilledButton(
              onPressed: canDecide ? () => _decide(true) : null,
              child: const Text('Approuver'),
            ),
          ],
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }
}
