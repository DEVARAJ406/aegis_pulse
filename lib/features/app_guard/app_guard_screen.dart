import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/session_guard.dart';
import '../../core/theme/aegis_theme.dart';

class AppGuardScreen extends StatefulWidget {
  const AppGuardScreen({super.key});

  @override
  State<AppGuardScreen> createState() => _AppGuardScreenState();
}

class _AppGuardScreenState extends State<AppGuardScreen> {
  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    final categories = ['All', 'Finance/UPI', 'Social', 'Media', 'Work', 'Emergency'];

    final filtered = guard.installedApps.where((app) {
      final matchesCategory = _selectedCategory == 'All' || app.category == _selectedCategory;
      final matchesQuery = _searchQuery.isEmpty ||
          app.appName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          app.packageName.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();

    final guardedCount = guard.guardedRules.values.where((r) => r.isGuarded).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'App Guard Manager',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  Chip(
                    label: Text('$guardedCount Guarded'),
                    backgroundColor: AegisColors.cyan.withValues(alpha: 0.14),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search installed apps...',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final cat = categories[idx];
                    return ChoiceChip(
                      label: Text(cat, style: const TextStyle(fontSize: 12)),
                      selected: _selectedCategory == cat,
                      onSelected: (_) => setState(() => _selectedCategory = cat),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'No matching apps found.',
                    style: TextStyle(color: AegisColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final app = filtered[idx];
                    final rule = guard.guardedRules[app.packageName];
                    final isGuarded = rule?.isGuarded ?? false;
                    final isEmergency = rule?.isEmergencyWhitelisted ?? false;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: app.iconBytes != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(app.iconBytes!, width: 40, height: 40),
                              )
                            : CircleAvatar(
                                backgroundColor: AegisColors.surfaceElevated,
                                child: Text(
                                  app.appName.isNotEmpty ? app.appName[0] : 'A',
                                  style: const TextStyle(color: AegisColors.cyan),
                                ),
                              ),
                        title: Text(app.appName, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${app.category} • ${app.packageName}',
                              style: const TextStyle(fontSize: 11, color: AegisColors.textSecondary),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: () => guard.toggleEmergencyWhitelist(app, !isEmergency),
                              child: Text(
                                isEmergency ? '★ Emergency Whitelisted' : '+ Allow in Emergency Mode',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isEmergency ? AegisColors.emerald : AegisColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        trailing: Switch(
                          value: isGuarded,
                          activeThumbColor: AegisColors.cyan,
                          onChanged: (v) => guard.toggleAppGuard(app, v),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
