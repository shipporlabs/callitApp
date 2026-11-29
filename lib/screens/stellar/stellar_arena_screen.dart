import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_exception.dart';
import '../../core/api/callit_api.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_icon.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/yes_no_bar.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

/// The live Stellar testnet arena, inside the app. Same backend as
/// callit.my/live: a funded testnet wallet in one tap, real bets on the
/// Soroban market contract, fees paid by Callit.
class StellarArenaScreen extends StatefulWidget {
  const StellarArenaScreen({super.key});

  @override
  State<StellarArenaScreen> createState() => _StellarArenaScreenState();
}

class _StellarArenaScreenState extends State<StellarArenaScreen> {
  static const _kToken = 'callit.arena.token';
  final _nick = TextEditingController();
  Timer? _poll;
  Map<String, dynamic>? _state;
  String? _token;
  String? _address;
  double? _balance;
  bool _claimable = false;
  bool _busy = false;
  double _amount = 2;
  String? _status;
  String? _statusLink;

  @override
  void initState() {
    super.initState();
    _restore();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _nick.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString(_kToken);
    if (t == null) return;
    try {
      final me = await callitApi.arenaMe(t);
      if (!mounted) return;
      setState(() {
        _token = t;
        _address = me['address'] as String?;
        _balance = (me['usdc'] as num?)?.toDouble();
        _claimable = me['claimable'] == true;
      });
    } catch (_) {}
  }

  Future<void> _refresh() async {
    try {
      final s = await callitApi.arenaState();
      if (!mounted) return;
      final wasOpen = _state?['status'] != 'resolved';
      setState(() => _state = s);
      if (wasOpen && s['status'] == 'resolved' && _token != null) _restore();
    } catch (_) {}
  }

  void _say(String text, [String? link]) => setState(() {
        _status = text;
        _statusLink = link;
      });

  String _err(Object e) => e is ApiException ? e.message : 'Something went wrong. Try again.';

  Future<void> _join() async {
    setState(() => _busy = true);
    _say('Creating your wallet on Stellar…');
    try {
      final d = await callitApi.arenaJoin(_nick.text.trim());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kToken, d['token'] as String);
      setState(() {
        _token = d['token'] as String;
        _address = d['address'] as String;
        _balance = (d['usdc'] as num?)?.toDouble() ?? 10;
      });
      _say('Wallet ready with 10 demo USDC.', d['fundingTxUrl'] as String?);
    } catch (e) {
      _say(_err(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _bet(bool yes) async {
    if (_token == null) return;
    setState(() => _busy = true);
    _say('Signing and sending your bet…');
    try {
      final d = await callitApi.arenaBet(_token!, yes, _amount);
      setState(() => _balance = (d['usdc'] as num?)?.toDouble());
      _say('${yes ? 'Yes' : 'No'} ${_amount.toStringAsFixed(0)} USDC is on chain.', d['txUrl'] as String?);
      _refresh();
    } catch (e) {
      _say(_err(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _topUp() async {
    if (_token == null) return;
    setState(() => _busy = true);
    try {
      final d = await callitApi.arenaTopUp(_token!);
      setState(() => _balance = (d['usdc'] as num?)?.toDouble());
      _say('Added 10 demo USDC.', d['txUrl'] as String?);
    } catch (e) {
      _say(_err(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _claim() async {
    if (_token == null) return;
    setState(() => _busy = true);
    try {
      final d = await callitApi.arenaClaim(_token!);
      setState(() {
        _balance = (d['usdc'] as num?)?.toDouble();
        _claimable = false;
      });
      _say('You received ${((d['payout'] as num?) ?? 0).toStringAsFixed(2)} USDC.', d['txUrl'] as String?);
    } catch (e) {
      _say(_err(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final resolved = s?['status'] == 'resolved';
    final yesPct = ((s?['yesPct'] as num?) ?? 50).toDouble();
    final recent = ((s?['recent'] as List?) ?? const []).cast<Map>();
    return Scaffold(
      appBar: AppBar(title: const Text('Live on Stellar')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Row(children: [
              Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.yes, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text('Testnet · every bet is a real transaction', style: AppTextStyles.caption),
            ]),
            const SizedBox(height: 12),
            Text((s?['question'] as String?) ?? 'Loading the market…', style: AppTextStyles.display(30)),
            const SizedBox(height: 16),
            if (resolved) _ResolvedCard(state: s!, onOpen: _open),
            _Card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                YesNoBar(yesPct: yesPct),
                const SizedBox(height: 12),
                Text('${((s?['totalUsdc'] as num?) ?? 0).toStringAsFixed(2)} USDC pooled · ${s?['players'] ?? 0} players · ${s?['bets'] ?? 0} bets',
                    style: AppTextStyles.caption),
              ]),
            ),
            const SizedBox(height: 12),
            if (_token == null)
              _Card(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Get a testnet wallet', style: AppTextStyles.body(17, weight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text('No seed phrase and no fees. You get 10 demo USDC.', style: AppTextStyles.caption),
                  const SizedBox(height: 14),
                  AppTextField(label: 'Name for the big screen', hint: 'Your name', controller: _nick),
                  const SizedBox(height: 14),
                  AppButton(label: 'Get my wallet', loading: _busy, onPressed: _busy ? null : _join),
                ]),
              )
            else
              _Card(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Your balance', style: AppTextStyles.caption),
                        Text('${(_balance ?? 0).toStringAsFixed(2)} USDC', style: AppTextStyles.display(28)),
                      ]),
                    ),
                    if (_address != null)
                      TextButton(
                        onPressed: () => _open('https://stellar.expert/explorer/testnet/account/$_address'),
                        child: Text('${_address!.substring(0, 4)}…${_address!.substring(_address!.length - 4)}'),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  if (!resolved) ...[
                    Row(
                      children: [1.0, 2.0, 5.0].map((a) {
                        final on = a == _amount;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(label: Text('${a.toStringAsFixed(0)} USDC'), selected: on, onSelected: (_) => setState(() => _amount = a)),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: _SideButton(label: 'Yes', color: AppColors.yes, onTap: _busy ? null : () => _bet(true))),
                      const SizedBox(width: 10),
                      Expanded(child: _SideButton(label: 'No', color: AppColors.no, onTap: _busy ? null : () => _bet(false))),
                    ]),
                  ],
                  if (resolved && _claimable) ...[
                    AppButton(label: 'Claim my winnings', variant: AppButtonVariant.secondary, loading: _busy, onPressed: _busy ? null : _claim),
                  ],
                  const SizedBox(height: 10),
                  AppButton(label: 'Add 10 demo USDC', variant: AppButtonVariant.outline, onPressed: _busy ? null : _topUp),
                ]),
              ),
            if (_status != null) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text(_status!, style: AppTextStyles.caption)),
                if (_statusLink != null) TextButton(onPressed: () => _open(_statusLink!), child: const Text('View transaction')),
              ]),
            ],
            const SizedBox(height: 18),
            Text('Latest bets', style: AppTextStyles.body(16, weight: FontWeight.w500)),
            const SizedBox(height: 6),
            if (recent.isEmpty) Text('No bets yet. Be the first.', style: AppTextStyles.caption),
            ...recent.take(8).map((b) {
              final yes = b['side'] == 'yes';
              return InkWell(
                onTap: () => _open(b['txUrl'] as String),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    Expanded(child: Text('${b['nickname']}', style: AppTextStyles.body(15), overflow: TextOverflow.ellipsis)),
                    Text('${yes ? 'Yes' : 'No'} ${((b['usdc'] as num?) ?? 0).toStringAsFixed(0)} USDC',
                        style: AppTextStyles.body(14, weight: FontWeight.w500, color: yes ? AppColors.yes : AppColors.no)),
                    const SizedBox(width: 6),
                    const AppIcon(Ic.arrowUpRight, size: 16, color: AppColors.slate),
                  ]),
                ),
              );
            }),
            const SizedBox(height: 16),
            Text('Fees are paid by Callit through fee-bump transactions. Testnet demo money only.', style: AppTextStyles.caption),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.mist, width: 1.2)),
        child: child,
      );
}

class _SideButton extends StatelessWidget {
  const _SideButton({required this.label, required this.color, this.onTap});
  final String label;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: SizedBox(height: 56, child: Center(child: Text(label, style: AppTextStyles.body(17, weight: FontWeight.w500, color: AppColors.white)))),
          ),
        ),
      );
}

class _ResolvedCard extends StatelessWidget {
  const _ResolvedCard({required this.state, required this.onOpen});
  final Map<String, dynamic> state;
  final Future<void> Function(String) onOpen;
  @override
  Widget build(BuildContext context) {
    final r = (state['resolution'] as Map?)?.cast<String, dynamic>();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.tint, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.highlight, width: 1.2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${state['winningYes'] == true ? 'Yes' : 'No'} won.', style: AppTextStyles.display(28)),
        const SizedBox(height: 4),
        Text('Resolved on chain with the SHA-256 of the evidence report.', style: AppTextStyles.caption),
        if (r != null) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 4, children: [
            TextButton(onPressed: () => onOpen(r['evidenceUrl'] as String), child: const Text('Read the evidence')),
            TextButton(onPressed: () => onOpen(r['txUrl'] as String), child: const Text('Resolution transaction')),
          ]),
        ],
      ]),
    );
  }
}
