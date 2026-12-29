import 'package:flutter/material.dart';

import '../../domain/entities/party_profile.dart';
import 'party_details_page.dart';

/// Compatibility route: every entry opens the same live, permission-scoped file.
class PartyDetailPage extends StatelessWidget {
  const PartyDetailPage({required this.profile, super.key});
  final PartyProfile profile;

  @override
  Widget build(BuildContext context) => PartyDetailsPage(profile: profile);
}
