import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/trip_models.dart';

class LocalStorageService {
  static const String _tripPlanKey = 'way_to_airport_trip_plan_v1';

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
}
