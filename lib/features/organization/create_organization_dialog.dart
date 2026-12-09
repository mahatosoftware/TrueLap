import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/organization_group_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Opens a dialog to create (or edit) an [Organization].
Future<Organization?> showCreateOrganizationDialog(
  BuildContext context, {
  Organization? initial,
  String creatorUserId = 'user_director_01',
}) async {
  final nameCtrl = TextEditingController(text: initial?.name ?? '');
  final addressCtrl = TextEditingController(text: initial?.address ?? '');
  final contactCtrl = TextEditingController(text: initial?.contactInfo ?? '');
  const types = [
    'Sports Club',
    'School',
    'College',
    'Corporate',
    'Sports Association',
    'Society',
    'Other',
  ];
  String selectedType = (initial != null && types.contains(initial.type)) ? initial.type : types.first;
  String? errorText;

  return showDialog<Organization>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.business_outlined, color: TrueLapColors.cyanAccent),
            const SizedBox(width: 8),
            Text(initial == null ? 'Create Organization' : 'Edit Organization'),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('field_org_name'),
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Organization Name *',
                    hintText: 'e.g. City Athletics Club',
                    border: const OutlineInputBorder(),
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('dropdown_org_type'),
                  initialValue: selectedType,
                  decoration: const InputDecoration(
                    labelText: 'Organization Type',
                    border: OutlineInputBorder(),
                  ),
                  items: types
                      .map((t) => DropdownMenuItem<String>(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => selectedType = val);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('field_org_address'),
                  controller: addressCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Location / City',
                    hintText: 'e.g. Kolkata, WB',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('field_org_contact'),
                  controller: contactCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Contact Info (Optional)',
                    hintText: 'e.g. contact@club.org or +91 98765 43210',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            key: const Key('btn_save_organization'),
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.emeraldVerified,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.check, size: 18),
            label: Text(initial == null ? 'Create Organization' : 'Save Changes'),
            onPressed: () {
              final trimmedName = nameCtrl.text.trim();
              if (trimmedName.isEmpty) {
                setDialogState(() => errorText = 'Organization name is required');
                return;
              }
              final org = initial != null
                  ? initial.copyWith(
                      name: trimmedName,
                      type: selectedType,
                      address: addressCtrl.text.trim(),
                      contactInfo: contactCtrl.text.trim(),
                    )
                  : OrganizationGroupService().buildNewOrganization(
                      name: trimmedName,
                      type: selectedType,
                      address: addressCtrl.text.trim(),
                      contactInfo: contactCtrl.text.trim(),
                      creatorUserId: (creatorUserId == 'user_director_01' &&
                              Firebase.apps.isNotEmpty &&
                              FirebaseAuth.instance.currentUser != null)
                          ? FirebaseAuth.instance.currentUser!.uid
                          : creatorUserId,
                    );
              Navigator.of(ctx).pop(org);
            },
          ),
        ],
      ),
    ),
  );
}
