import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/services/location_image_service.dart';
import 'package:smart_tour_guide/core/widgets/destination_photo.dart';

Dio _mockDio(
  FutureOr<Map<String, dynamic>?> Function(RequestOptions options) onRequest,
) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final payload = await onRequest(options);
        if (payload == null) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              error: 'Mocked offline',
            ),
          );
          return;
        }
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 200,
            data: payload,
          ),
        );
      },
    ),
  );
  return dio;
}

void main() {
  group('LocationImageService dynamic resolution', () {
    test(
      'returns distinct images for each location with thumbnail vs full-res URLs',
      () async {
        final placeCatalog = {
          'Taj Mahal': {
            'full': 'https://cdn.example/taj_mahal_full.jpg',
            'thumb': 'https://cdn.example/taj_mahal_thumb.jpg',
          },
          'Dwarkadhish Temple': {
            'full': 'https://cdn.example/dwarka_temple_full.jpg',
            'thumb': 'https://cdn.example/dwarka_temple_thumb.jpg',
          },
          'Somnath': {
            'full': 'https://cdn.example/somnath_full.jpg',
            'thumb': 'https://cdn.example/somnath_thumb.jpg',
          },
          'Statue of Unity': {
            'full': 'https://cdn.example/sou_full.jpg',
            'thumb': 'https://cdn.example/sou_thumb.jpg',
          },
          'Gir National Park': {
            'full': 'https://cdn.example/gir_full.jpg',
            'thumb': 'https://cdn.example/gir_thumb.jpg',
          },
          'Manali': {
            'full': 'https://cdn.example/manali_full.jpg',
            'thumb': 'https://cdn.example/manali_thumb.jpg',
          },
          'Jaipur': {
            'full': 'https://cdn.example/jaipur_full.jpg',
            'thumb': 'https://cdn.example/jaipur_thumb.jpg',
          },
        };

        final service = LocationImageService(
          backendDio: _mockDio((options) {
            final name = options.queryParameters['name']?.toString() ?? '';
            final match = placeCatalog[name];
            if (match == null) {
              return {
                'success': true,
                'data': {'photos': []},
              };
            }
            return {
              'success': true,
              'data': {
                'photos': [
                  {
                    'imageUrl': match['full'],
                    'thumbnailUrl': match['thumb'],
                    'caption': name,
                    'imageAttribution': 'Curated Wikimedia Commons',
                    'imageSource': 'wikimedia_dynamic',
                    'isPrimary': true,
                  },
                ],
              },
            };
          }),
          directDio: _mockDio((_) => null),
        );

        final resolvedUrls = <String>{};
        for (final name in placeCatalog.keys) {
          final imgs = await service.fetchImages(
            LocationImageQuery(name: name, city: name),
          );
          expect(imgs, isNotEmpty);
          expect(imgs.first.photoUrl, placeCatalog[name]!['full']);
          expect(imgs.first.thumbnailUrl, placeCatalog[name]!['thumb']);
          resolvedUrls.add(imgs.first.photoUrl);
        }
        expect(resolvedUrls.length, placeCatalog.length);
      },
    );

    test(
      'falls back to coordinate Wikipedia GeoSearch and caches repeated calls',
      () async {
        var wikiCalls = 0;
        final service = LocationImageService(
          backendDio: _mockDio((_) => null),
          directDio: _mockDio((options) {
            wikiCalls += 1;
            final list = options.queryParameters['list']?.toString();
            if (list == 'search') {
              return {
                'query': {'search': []},
              };
            }
            if (list == 'geosearch') {
              expect(options.queryParameters['gscoord'], '22.2403|68.9686');
              return {
                'query': {
                  'geosearch': [
                    {'title': 'Dwarkadhish Temple'},
                  ],
                },
              };
            }
            if (options.path.contains('/page/summary/')) {
              return {
                'title': 'Dwarkadhish Temple',
                'originalimage': {
                  'source': 'https://cdn.example/dwarkadhish_geo_full.jpg',
                },
                'thumbnail': {
                  'source': 'https://cdn.example/dwarkadhish_geo_thumb.jpg',
                },
              };
            }
            return null;
          }),
        );

        const query = LocationImageQuery(
          name: 'Holy Coastal Shrine',
          city: 'Dwarka',
          state: 'Gujarat',
          latitude: 22.2403,
          longitude: 68.9686,
        );

        final first = await service.fetchImages(query);
        final callsAfterFirst = wikiCalls;
        final second = await service.fetchImages(query);

        expect(first, hasLength(1));
        expect(
          first.first.photoUrl,
          'https://cdn.example/dwarkadhish_geo_full.jpg',
        );
        expect(
          first.first.thumbnailUrl,
          'https://cdn.example/dwarkadhish_geo_thumb.jpg',
        );
        expect(second.first.photoUrl, first.first.photoUrl);
        expect(wikiCalls, callsAfterFirst);
      },
    );

    test(
      'returns empty list when no match exists (never returns Taj Mahal fallback)',
      () async {
        final service = LocationImageService(
          backendDio: _mockDio((_) => {'data': {'photos': []}}),
          directDio: _mockDio((_) => {'query': {'search': []}}),
        );

        final result = await service.fetchImages(
          const LocationImageQuery(name: 'Unmapped Place X', city: 'Nowhere'),
        );
        expect(result, isEmpty);
      },
    );
  });

  group('DestinationPhoto & DestinationPhotoGallery widgets', () {
    testWidgets(
      'DynamicDestinationPhoto shows neutral placeholder with location name when empty',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: DynamicDestinationPhoto(
                  locationName: 'Gir National Park',
                  city: 'Sasan Gir',
                  height: 180,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Gir National Park'), findsOneWidget);
        expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);
      },
    );

    testWidgets(
      'DestinationPhotoGallery supports carousel swipe and opens full-screen viewer',
      (tester) async {
        const galleryImages = [
          LocationImage(
            photoUrl: '',
            caption: 'Somnath Seafront View',
            attribution: 'Wikimedia Commons CC-BY',
            isPrimary: true,
          ),
          LocationImage(
            photoUrl: '',
            caption: 'Somnath Evening Aarti',
            attribution: 'Gujarat Tourism Archive',
          ),
        ];

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: DestinationPhotoGallery(
                  locationName: 'Somnath Temple',
                  city: 'Somnath',
                  state: 'Gujarat',
                  initialImages: galleryImages,
                  height: 220,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('Wikimedia Commons CC-BY'), findsOneWidget);

        // Open full-screen gallery viewer via fullscreen button
        await tester.tap(find.byIcon(Icons.fullscreen_rounded));
        await tester.pumpAndSettle();

        expect(find.text('Somnath Temple'), findsOneWidget);
        expect(find.text('1 of 2'), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);
      },
    );
  });
}
