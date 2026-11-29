import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app/full_app.dart';
import 'core/api_client.dart';
import 'rewards/data/reward_repository.dart';
import 'rewards/presentation/manage_rewards_page.dart';

void main() {
  const configuredUrl = String.fromEnvironment('PHERK_API_BASE_URL');
  final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : '127.0.0.1';
  final baseUrl = configuredUrl.isEmpty ? 'http://$host:8080' : configuredUrl;
  runApp(PherkCoffeeApplication(api: ApiClient(Uri.parse(baseUrl))));
}

class PherkCoffeeApp extends StatelessWidget {
  const PherkCoffeeApp({
    super.key,
    required this.repository,
    required this.cafeId,
    this.cafeName = 'Bloom & Bean',
  });

  final RewardRepository repository;
  final int cafeId;
  final String cafeName;

  @override
  Widget build(BuildContext context) {
    const coffee = Color(0xFF442B20);
    const terracotta = Color(0xFFA83F23);
    const cream = Color(0xFFF8F3EB);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PherkCoffee — Manage rewards',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: cream,
        colorScheme: ColorScheme.fromSeed(
          seedColor: terracotta,
          primary: terracotta,
          secondary: coffee,
          surface: const Color(0xFFFFFCF7),
        ),
        textTheme: const TextTheme(
          displaySmall: TextStyle(
            fontFamily: 'Georgia',
            fontSize: 42,
            fontWeight: FontWeight.w700,
            color: coffee,
          ),
          headlineSmall: TextStyle(
            fontFamily: 'Georgia',
            fontWeight: FontWeight.w700,
            color: coffee,
          ),
          titleMedium: TextStyle(fontWeight: FontWeight.w700, color: coffee),
          bodyMedium: TextStyle(color: Color(0xFF674E43)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      home: ManageRewardsPage(
        repository: repository,
        cafeId: cafeId,
        cafeName: cafeName,
      ),
    );
  }
}
