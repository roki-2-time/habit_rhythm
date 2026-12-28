import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:retrofit/retrofit.dart';

part 'weather.g.dart';

class WeatherLocation {
  const WeatherLocation(this.latitude, this.longitude, {required this.isLocal});

  static const almaty = WeatherLocation(43.24, 76.95, isLocal: false);
  final double latitude;
  final double longitude;
  final bool isLocal;

  static Future<WeatherLocation> fromDevice() async {
    if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
      return almaty;
    }

    try {
      if (!kIsWeb) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          return almaty;
        }
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 7),
        ),
      ).timeout(const Duration(seconds: 8));
      // A kilometre-scale location is sufficient for a local forecast.
      return WeatherLocation(
        (position.latitude * 100).round() / 100,
        (position.longitude * 100).round() / 100,
        isLocal: true,
      );
    } catch (_) {
      return almaty;
    }
  }
}

class WalkingWeather {
  const WalkingWeather({
    this.temperature,
    this.apparent,
    this.wind,
    this.humidity,
    this.code,
    this.isDay = true,
  });

  final double? temperature;
  final double? apparent;
  final double? wind;
  final double? humidity;
  final int? code;
  final bool isDay;

  factory WalkingWeather.fromJson(Map<String, dynamic> json) {
    final current = json['current'] as Map<String, dynamic>?;
    return WalkingWeather(
      temperature: (current?['temperature_2m'] as num?)?.toDouble(),
      apparent: (current?['apparent_temperature'] as num?)?.toDouble(),
      wind: (current?['wind_speed_10m'] as num?)?.toDouble(),
      humidity: (current?['relative_humidity_2m'] as num?)?.toDouble(),
      code: (current?['weather_code'] as num?)?.toInt(),
      isDay: current?['is_day'] != 0,
    );
  }
}

@RestApi(baseUrl: 'https://api.open-meteo.com')
abstract class WeatherApi {
  factory WeatherApi(Dio dio) = _WeatherApi;

  @GET('/v1/forecast')
  Future<WalkingWeather> current(
    @Query('latitude') double latitude,
    @Query('longitude') double longitude,
    @Query('current') String fields,
  );
}

Future<WalkingWeather> fetchWeather(WeatherLocation location) async {
  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 10),
  ));
  try {
    return await WeatherApi(dio).current(
      location.latitude,
      location.longitude,
      'temperature_2m,apparent_temperature,wind_speed_10m,relative_humidity_2m,weather_code,is_day',
    );
  } finally {
    dio.close();
  }
}
