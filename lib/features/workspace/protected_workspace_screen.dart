import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/session_guard.dart';
import '../../core/storage/encrypted_database.dart';
import '../../core/theme/aegis_theme.dart';

class ProtectedWorkspaceScreen extends StatelessWidget {
  const ProtectedWorkspaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Column(
        children: const [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AegisColors.cyan,
            labelColor: AegisColors.cyan,
            unselectedLabelColor: AegisColors.textSecondary,
            tabs: [
              Tab(icon: Icon(Icons.account_balance_wallet_outlined, size: 18), text: 'Wallet / UPI'),
              Tab(icon: Icon(Icons.note_alt_outlined, size: 18), text: 'Private Notes'),
              Tab(icon: Icon(Icons.article_outlined, size: 18), text: 'Confidential Feed'),
              Tab(icon: Icon(Icons.enhanced_encryption_outlined, size: 18), text: 'Secret Vault'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _WalletUpiTab(),
                _PrivateNotesTab(),
                _ConfidentialFeedTab(),
                _SecretVaultTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletUpiTab extends StatefulWidget {
  const _WalletUpiTab();

  @override
  State<_WalletUpiTab> createState() => _WalletUpiTabState();
}

class _WalletUpiTabState extends State<_WalletUpiTab> {
  final _upiCtrl = TextEditingController(text: 'merchant@upi');
  final _amountCtrl = TextEditingController();
  double _balance = 148920.50;
  String _txFeedback = '';

  @override
  void dispose() {
    _upiCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    final masked = guard.shouldMaskSensitiveData;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF13253E), Color(0xFF0E1726)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: masked ? AegisColors.amber : AegisColors.cyan.withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'AegisBank Savings •••• 4829',
                    style: TextStyle(color: AegisColors.textSecondary, fontSize: 13),
                  ),
                  Icon(
                    masked ? Icons.visibility_off : Icons.verified_user,
                    color: masked ? AegisColors.amber : AegisColors.emerald,
                    size: 18,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                masked ? '₹ ••,•••.•• (Auto-Masked)' : '₹ ${_balance.toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: masked ? AegisColors.amber : Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                masked
                    ? 'Trust < 70% or Guest Mode active: financial fields shielded.'
                    : 'Zero-Trust Verified • Transfers authorized',
                style: TextStyle(
                  fontSize: 12,
                  color: masked ? AegisColors.amber : AegisColors.emerald,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Instant UPI Transfer Simulator', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: _upiCtrl,
                  decoration: const InputDecoration(labelText: 'Recipient UPI ID'),
                  onChanged: (v) => guard.telemetryCollector.trackTextLengthDelta(v.length),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount (₹)', hintText: '500'),
                  onChanged: (v) => guard.telemetryCollector.trackTextLengthDelta(v.length),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: masked
                        ? null
                        : () {
                            final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
                            if (amt <= 0 || amt > _balance) {
                              setState(() => _txFeedback = 'Enter a valid amount within balance.');
                              return;
                            }
                            setState(() {
                              _balance -= amt;
                              _txFeedback = 'Transferred ₹${amt.toStringAsFixed(2)} to ${_upiCtrl.text}';
                              _amountCtrl.clear();
                            });
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AegisColors.cyan,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.send),
                    label: Text(masked ? 'Transfers Frozen (Low Trust)' : 'Authorize UPI Transfer'),
                  ),
                ),
                if (_txFeedback.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(_txFeedback, style: const TextStyle(color: AegisColors.emerald, fontSize: 12)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PrivateNotesTab extends StatefulWidget {
  const _PrivateNotesTab();

  @override
  State<_PrivateNotesTab> createState() => _PrivateNotesTabState();
}

class _PrivateNotesTabState extends State<_PrivateNotesTab> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  int? _editingId;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  void _loadForEdit(ProtectedNote note) {
    setState(() {
      _editingId = note.id;
      _titleCtrl.text = note.title;
      _bodyCtrl.text = note.body;
    });
    context.read<SessionGuard>().telemetryCollector.resetTextBaseline(note.body.length);
  }

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Encrypted Note Editor (Keystroke Dynamics Active)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Typing here feeds dwell/flight cadence only — zero raw text is ever logged.',
                  style: TextStyle(fontSize: 11, color: AegisColors.textSecondary),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: 'Note Title'),
                  onChanged: (v) => guard.telemetryCollector.trackTextLengthDelta(v.length),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Encrypted Content',
                    hintText: 'Write continuously to observe real-time Keystroke Match %...',
                  ),
                  onChanged: (v) => guard.telemetryCollector.trackTextLengthDelta(v.length),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_editingId != null)
                      TextButton(
                        onPressed: () => setState(() {
                          _editingId = null;
                          _titleCtrl.clear();
                          _bodyCtrl.clear();
                        }),
                        child: const Text('Cancel'),
                      ),
                    FilledButton.icon(
                      onPressed: () async {
                        if (_titleCtrl.text.trim().isEmpty) return;
                        await guard.saveNote(ProtectedNote(
                          id: _editingId,
                          title: _titleCtrl.text.trim(),
                          body: _bodyCtrl.text.trim(),
                          updatedAt: DateTime.now(),
                        ));
                        setState(() {
                          _editingId = null;
                          _titleCtrl.clear();
                          _bodyCtrl.clear();
                        });
                      },
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Save to SQLCipher'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final note in guard.notes)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(note.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                note.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AegisColors.textSecondary, fontSize: 12),
              ),
              onTap: () => _loadForEdit(note),
              trailing: note.id == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.delete_outline, color: AegisColors.crimson, size: 20),
                      onPressed: () => guard.deleteNote(note.id!),
                    ),
            ),
          ),
      ],
    );
  }
}

class _ConfidentialFeedTab extends StatelessWidget {
  const _ConfidentialFeedTab();

  static const _reports = [
    (
      'Q4 Treasury & Liquidity Brief',
      'CONFIDENTIAL',
      'Reserve ratios maintained above 18.4%. Scroll naturally to stream swipe velocity & angle variance.'
    ),
    (
      'Zero-Trust Mobile Endpoint Audit',
      'INTERNAL',
      'Continuous behavioral authentication eliminated 99.2% of post-unlock session hijacking attempts.'
    ),
    (
      'Incident Response Playbook #07',
      'RESTRICTED',
      'If device snatch occurs post-biometric unlock, step-up overlay triggers within 3-5 seconds.'
    ),
    (
      'Biometric Drift Research Findings',
      'RESEARCH',
      'EMA smoothing + Drift Watch buffer (45-69%) reduces false rejections during walking & fatigue.'
    ),
    (
      'Cloudless SQLCipher Key Rotation',
      'SECURITY',
      'AES-256 master key bound strictly to Android Keystore via EncryptedSharedPreferences.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _reports.length,
      itemBuilder: (_, idx) {
        final item = _reports[idx];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AegisColors.cyan.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.$2,
                    style: const TextStyle(
                      color: AegisColors.cyan,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(item.$1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  item.$3,
                  style: const TextStyle(color: AegisColors.textSecondary, fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SecretVaultTab extends StatefulWidget {
  const _SecretVaultTab();

  @override
  State<_SecretVaultTab> createState() => _SecretVaultTabState();
}

class _SecretVaultTabState extends State<_SecretVaultTab> {
  final _labelCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();

  @override
  void dispose() {
    _labelCtrl.dispose();
    _valueCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    if (!guard.isVaultAccessible) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_clock, color: AegisColors.amber, size: 44),
                  const SizedBox(height: 12),
                  const Text(
                    'High-Trust Vault Gated',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Secret Vault requires Trust >= 75% in Owner Active mode.\nCurrent Trust: ${guard.trustScore.toStringAsFixed(0)}%',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AegisColors.textSecondary, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Add Encrypted Credential', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                TextField(
                  controller: _labelCtrl,
                  decoration: const InputDecoration(labelText: 'Label (e.g. Hardware Key PIN)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _valueCtrl,
                  decoration: const InputDecoration(labelText: 'Secret Value'),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () async {
                      if (_labelCtrl.text.trim().isEmpty || _valueCtrl.text.trim().isEmpty) return;
                      await guard.addVaultSecret(VaultSecretItem(
                        label: _labelCtrl.text.trim(),
                        category: 'Personal',
                        secretValue: _valueCtrl.text.trim(),
                      ));
                      _labelCtrl.clear();
                      _valueCtrl.clear();
                    },
                    child: const Text('Store Secret'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final item in guard.vaultSecrets)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.vpn_key_outlined, color: AegisColors.emerald),
              title: Text(item.label, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                item.secretValue,
                style: const TextStyle(fontFamily: 'monospace', color: AegisColors.cyan),
              ),
              trailing: Chip(label: Text(item.category, style: const TextStyle(fontSize: 11))),
            ),
          ),
      ],
    );
  }
}
