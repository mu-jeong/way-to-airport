import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/trip_models.dart';

class LocalStorageService {
  static const String _tripPlanKey = 'way_to_airport_trip_plan_v1';
  static const String _themeModeKey = 'way_to_airport_theme_mode_v1';

  Future<TripPlan?> loadTripPlan() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_tripPlanKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return TripPlan.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTripPlan(TripPlan plan) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tripPlanKey, jsonEncode(plan.toJson()));
  }

  Future<void> clearTripPlan() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tripPlanKey);
  }

  Future<ThemeMode> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_themeModeKey);
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_themeModeKey, raw);
  }
}
