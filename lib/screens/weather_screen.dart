import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../services/weather.dart';

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key, required this.active});
  final bool active;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  Future<WalkingWeather>? request;
  WeatherLocation location = WeatherLocation.almaty;
  bool loading = false;
  bool locating = false;

  @override
  void initState() {
    super.initState();
    loadOnOpen();
  }

  @override
  void didUpdateWidget(WeatherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active) loadOnOpen();
  }

  void loadOnOpen() {
    if (widget.active && request == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active && request == null) {
          refresh(findLocation: true);
        }
      });
    }
  }

  void refresh({bool findLocation = false}) {
    if (loading) return;
    setState(() {
      loading = true;
      locating = findLocation;
      request = load(findLocation);
    });
  }

  Future<WalkingWeather> load(bool findLocation) async {
    try {
      if (findLocation) {
        final result = await WeatherLocation.fromDevice();
        if (mounted) {
          setState(() {
            location = result;
            locating = false;
          });
        }
      }
      return await fetchWeather(location);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final place = location.isLocal
        ? tr(context, 'Рядом с вами', 'Жақын маңда', 'Near you')
        : tr(context, 'Алматы', 'Алматы', 'Almaty');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Text(
            tr(context, 'Погода для прогулки', 'Серуенге арналған ауа райы',
                'Walking weather'),
            style: text.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        FutureBuilder<WalkingWeather>(
          future: request,
          builder: (context, snapshot) {
            final weather = snapshot.data;
            if (snapshot.connectionState == ConnectionState.waiting ||
                request == null) {
              return Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(locating
                            ? tr(
                                context,
                                'Определяем местоположение…',
                                'Орналасқан жерді анықтау…',
                                'Finding your location…')
                            : tr(context, 'Загружаем погоду…',
                                'Ауа райы жүктелуде…', 'Loading weather…')),
                        const SizedBox(height: 16),
                        const LinearProgressIndicator(),
                      ]),
                ),
              );
            }
            if (snapshot.hasError || weather?.temperature == null) {
              return Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(place, style: text.titleMedium),
                        const SizedBox(height: 6),
                        Text(snapshot.hasError
                            ? tr(
                                context,
                                'Не удалось загрузить погоду. Проверьте интернет.',
                                'Ауа райын жүктеу мүмкін болмады. Интернетті тексеріңіз.',
                                'Could not load weather. Check your connection.')
                            : tr(
                                context,
                                'Сервис вернул пустые данные.',
                                'Сервис бос деректер қайтарды.',
                                'The service returned no data.')),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: loading ? null : refresh,
                          icon: const Icon(Icons.refresh),
                          label: Text(
                              tr(context, 'Повторить', 'Қайталау', 'Retry')),
                        ),
                      ]),
                ),
              );
            }
            return WeatherOverview(weather: weather!, place: place);
          },
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: loading ? null : () => refresh(findLocation: true),
            icon: const Icon(Icons.my_location_rounded),
            label: Text(tr(context, 'Моё местоположение',
                'Менің орналасқан жерім', 'My location')),
          ),
          TextButton.icon(
            onPressed: loading ? null : refresh,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(tr(context, 'Обновить', 'Жаңарту', 'Refresh')),
          ),
        ]),
        if (!location.isLocal && !locating) ...[
          const SizedBox(height: 8),
          Text(
              tr(
                  context,
                  'Если геопозиция недоступна, показываем погоду Алматы.',
                  'Геолокация қолжетімсіз болса, Алматының ауа райын көрсетеміз.',
                  'When location is unavailable, weather for Almaty is shown.'),
              style: text.bodySmall),
        ],
        const SizedBox(height: 8),
        Text('Open-Meteo', style: text.bodySmall),
      ],
    );
  }
}

class WeatherOverview extends StatelessWidget {
  const WeatherOverview(
      {super.key, required this.weather, required this.place});
  final WalkingWeather weather;
  final String place;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String condition) = switch (weather.code) {
      0 => (
          weather.isDay ? Icons.wb_sunny_outlined : Icons.nightlight_round,
          tr(context, 'Ясно', 'Ашық', 'Clear'),
        ),
      1 || 2 => (
          Icons.wb_cloudy_outlined,
          tr(context, 'Переменная облачность', 'Ала бұлтты', 'Partly cloudy')
        ),
      3 => (
          Icons.cloud_outlined,
          tr(context, 'Пасмурно', 'Бұлтты', 'Overcast')
        ),
      45 || 48 => (Icons.foggy, tr(context, 'Туман', 'Тұман', 'Fog')),
      71 || 73 || 75 || 77 || 85 || 86 => (
          Icons.ac_unit,
          tr(context, 'Снег', 'Қар', 'Snow')
        ),
      95 || 96 || 99 => (
          Icons.thunderstorm_outlined,
          tr(context, 'Гроза', 'Найзағай', 'Thunderstorm')
        ),
      final int code when code >= 51 && code <= 82 => (
          Icons.water_drop_outlined,
          tr(context, 'Дождь', 'Жаңбыр', 'Rain')
        ),
      _ => (
          Icons.thermostat,
          tr(context, 'Текущая погода', 'Ағымдағы ауа райы', 'Current weather')
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(colors: [
              const Color(0xFF39294C),
              weather.isDay ? const Color(0xFF6F4D82) : const Color(0xFF2C3358),
            ]),
          ),
          child: Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(place,
                      style: const TextStyle(
                          color: Color(0xFFF0DDF4),
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('${weather.temperature!.round()}°',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 54,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      )),
                  Text(condition,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 16)),
                ])),
            const SizedBox(width: 12),
            Icon(icon, color: const Color(0xFFFFE3AA), size: 54),
          ]),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (weather.apparent case final value?)
            Chip(
                avatar: const Icon(Icons.thermostat),
                label: Text(
                    '${tr(context, 'Ощущается', 'Сезілуі', 'Feels like')} ${value.round()}°')),
          if (weather.wind case final value?)
            Chip(
                avatar: const Icon(Icons.air_rounded),
                label: Text(
                    '${tr(context, 'Ветер', 'Жел', 'Wind')} ${value.round()} ${tr(context, 'км/ч', 'км/сағ', 'km/h')}')),
          if (weather.humidity case final value?)
            Chip(
                avatar: const Icon(Icons.water_drop_outlined),
                label: Text(
                    '${tr(context, 'Влажность', 'Ылғалдылық', 'Humidity')} ${value.round()}%')),
        ]),
      ],
    );
  }
}
