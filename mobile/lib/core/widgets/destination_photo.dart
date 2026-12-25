import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../network/api_client.dart';
import '../services/location_image_service.dart';
import '../theme/app_colors.dart';

/// Displays a destination photo with smooth loading shimmer and a **neutral**
/// placeholder displaying the exact location name when unavailable.
/// Never displays an unrelated landmark image (such as Taj Mahal) as a default.
class DestinationPhoto extends StatelessWidget {
  const DestinationPhoto({
    super.key,
    required this.imageUrl,
    required this.title,
    this.height = 160,
    this.width = double.infinity,
    this.borderRadius = 12,
    this.fallbackIcon = Icons.location_on_outlined,
    this.cacheWidth,
    this.fit = BoxFit.cover,
  });

  final String imageUrl;
  final String title;
  final double height;
  final double width;
  final double borderRadius;
  final IconData fallbackIcon;
  final int? cacheWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final trimmed = imageUrl.trim();
    final isAsset = trimmed.startsWith('assets/');
    final resolvedNetworkUrl = (!isAsset && trimmed.startsWith('/'))
        ? '${ApiClient.instance.dio.options.baseUrl.replaceFirst(RegExp(r'/api/?$'), '')}$trimmed'
        : trimmed;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        width: width,
        child: trimmed.isEmpty
            ? _NeutralLocationPlaceholder(
                title: title,
                icon: fallbackIcon,
                isLoading: false,
              )
            : isAsset
                ? Image.asset(
                    trimmed,
                    fit: fit,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, error, stackTrace) {
                      return _NeutralLocationPlaceholder(
                        title: title,
                        icon: fallbackIcon,
                        isLoading: false,
                      );
                    },
                  )
                : Image.network(
                    resolvedNetworkUrl,
                    fit: fit,
                    cacheWidth: cacheWidth,
                    filterQuality: FilterQuality.high,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return _NeutralLocationPlaceholder(
                        title: title,
                        icon: fallbackIcon,
                        isLoading: true,
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return _NeutralLocationPlaceholder(
                        title: title,
                        icon: fallbackIcon,
                        isLoading: false,
                      );
                    },
                  ),
      ),
    );
  }
}

/// Automatically resolves authentic location-specific photos via [LocationImageService]
/// when [imageUrl] is empty (e.g. dynamically searched places or map pins).
class DynamicDestinationPhoto extends ConsumerWidget {
  const DynamicDestinationPhoto({
    super.key,
    required this.locationName,
    this.city = '',
    this.state = '',
    this.latitude,
    this.longitude,
    this.destinationId,
    this.imageUrl = '',
    this.seedUrls = const [],
    this.height = 160,
    this.width = double.infinity,
    this.borderRadius = 12,
    this.thumbnailMode = true,
  });

  final String locationName;
  final String city;
  final String state;
  final double? latitude;
  final double? longitude;
  final String? destinationId;
  final String imageUrl;
  final List<String> seedUrls;
  final double height;
  final double width;
  final double borderRadius;
  final bool thumbnailMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (imageUrl.trim().isNotEmpty) {
      return DestinationPhoto(
        imageUrl: imageUrl,
        title: locationName,
        height: height,
        width: width,
        borderRadius: borderRadius,
        cacheWidth: thumbnailMode ? 480 : null,
      );
    }

    final query = LocationImageQuery(
      name: locationName,
      city: city,
      state: state,
      latitude: latitude,
      longitude: longitude,
      destinationId: destinationId,
      seedUrls: seedUrls,
    );
    final asyncImages = ref.watch(locationImagesProvider(query));
    final resolvedUrl = asyncImages.maybeWhen(
      data: (list) {
        if (list.isEmpty) return '';
        return thumbnailMode ? list.first.thumbnailUrl : list.first.photoUrl;
      },
      orElse: () => '',
    );

    return DestinationPhoto(
      imageUrl: resolvedUrl,
      title: locationName,
      height: height,
      width: width,
      borderRadius: borderRadius,
      cacheWidth: thumbnailMode ? 480 : null,
    );
  }
}

/// Multi-image interactive gallery / carousel for Destination Details screen.
class DestinationPhotoGallery extends ConsumerStatefulWidget {
  const DestinationPhotoGallery({
    super.key,
    required this.locationName,
    this.city = '',
    this.state = '',
    this.latitude,
    this.longitude,
    this.destinationId,
    this.initialImages = const [],
    this.seedUrls = const [],
    this.height = 230,
  });

  final String locationName;
  final String city;
  final String state;
  final double? latitude;
  final double? longitude;
  final String? destinationId;
  final List<LocationImage> initialImages;
  final List<String> seedUrls;
  final double height;

  @override
  ConsumerState<DestinationPhotoGallery> createState() =>
      _DestinationPhotoGalleryState();
}

class _DestinationPhotoGalleryState
    extends ConsumerState<DestinationPhotoGallery> {
  static const List<LocationImage> _somnathGalleryImages = [
    LocationImage(
      photoUrl: 'assets/destinations/somnath_1.jpg',
      thumbnailUrl: 'assets/destinations/somnath_1.jpg',
      caption: 'Somnath Temple — Main Featured Shrine',
      attribution: 'Somnath Temple',
      isPrimary: true,
      sortOrder: 1,
    ),
    LocationImage(
      photoUrl: 'assets/destinations/somnath_2.jpg',
      thumbnailUrl: 'assets/destinations/somnath_2.jpg',
      caption: 'Somnath Temple — Heritage Complex Courtyard',
      attribution: 'Somnath Temple',
      sortOrder: 2,
    ),
    LocationImage(
      photoUrl: 'assets/destinations/somnath_3.jpg',
      thumbnailUrl: 'assets/destinations/somnath_3.jpg',
      caption: 'Somnath Temple — Sacred Shiva Statue View',
      attribution: 'Somnath Temple',
      sortOrder: 3,
    ),
  ];

  static const int _virtualLoopAnchor = 3000;

  late final PageController _pageController;
  Timer? _autoSlideTimer;
  Timer? _resumeTimer;
  int _currentIndex = 0;
  bool _isInteracting = false;

  bool get _isSomnathTemple =>
      widget.destinationId == '3' ||
      (widget.locationName.trim().toLowerCase() == 'somnath temple' &&
          widget.initialImages.isEmpty);

  bool get _isStatueOfUnity =>
      widget.destinationId == '1' ||
      (widget.locationName.trim().toLowerCase() == 'statue of unity' &&
          widget.initialImages.isEmpty);

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: _isSomnathTemple ? _virtualLoopAnchor : 0,
    );
    if (_isSomnathTemple) {
      _startAutoSlideTimer();
    }
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _resumeTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _startAutoSlideTimer() {
    _autoSlideTimer?.cancel();
    if (!_isSomnathTemple) return;
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _isInteracting || !_pageController.hasClients) return;
      _pageController.nextPage(
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  void _pauseAutoSlide() {
    if (!_isSomnathTemple) return;
    _isInteracting = true;
    _autoSlideTimer?.cancel();
    _resumeTimer?.cancel();
  }

  void _resumeAutoSlide() {
    if (!_isSomnathTemple || !_isInteracting) return;
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _isInteracting = false;
      _startAutoSlideTimer();
    });
  }

  void _openFullScreen(
    BuildContext context,
    List<LocationImage> images,
    int initialIndex,
  ) {
    _pauseAutoSlide();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => _FullScreenGalleryViewer(
              title: widget.locationName,
              images: images,
              initialIndex: initialIndex,
            ),
          ),
        )
        .whenComplete(_resumeAutoSlide);
  }

  @override
  Widget build(BuildContext context) {
    final List<LocationImage> gallery;
    if (_isSomnathTemple) {
      gallery = _somnathGalleryImages;
    } else if (_isStatueOfUnity) {
      gallery = const [
        LocationImage(
          photoUrl: 'assets/destinations/statue_of_unity.png',
          thumbnailUrl: 'assets/destinations/statue_of_unity.png',
          caption: 'Statue of Unity, Ekta Nagar',
          attribution: 'Statue of Unity',
          isPrimary: true,
          sortOrder: 1,
        ),
      ];
    } else {
      final query = LocationImageQuery(
        name: widget.locationName,
        city: widget.city,
        state: widget.state,
        latitude: widget.latitude,
        longitude: widget.longitude,
        destinationId: widget.destinationId,
        seedUrls: widget.seedUrls,
      );
      final dynamicAsync = ref.watch(locationImagesProvider(query));
      final dynamicList = dynamicAsync.maybeWhen(
        data: (list) => list,
        orElse: () => const <LocationImage>[],
      );

      gallery = <LocationImage>[
        ...widget.initialImages,
        for (final d in dynamicList)
          if (!widget.initialImages.any((e) => e.photoUrl == d.photoUrl)) d,
      ];
    }

    if (gallery.isEmpty) {
      return DestinationPhoto(
        imageUrl: '',
        title: widget.locationName,
        height: widget.height,
        borderRadius: 14,
      );
    }

    final safeIdx = _currentIndex.clamp(0, gallery.length - 1);
    final activeImage = gallery[safeIdx];

    void openFull(int startIndex) =>
        _openFullScreen(context, gallery, startIndex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: widget.height,
            color: (_isSomnathTemple || _isStatueOfUnity)
                ? const Color(0xFF0E1726)
                : null,
            child: Listener(
              onPointerDown: (_) => _pauseAutoSlide(),
              onPointerUp: (_) => _resumeAutoSlide(),
              onPointerCancel: (_) => _resumeAutoSlide(),
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (_isSomnathTemple) {
                    if (notification is ScrollStartNotification &&
                        notification.dragDetails != null) {
                      _pauseAutoSlide();
                    } else if (notification is ScrollEndNotification &&
                        _isInteracting) {
                      _resumeAutoSlide();
                    }
                  }
                  return false;
                },
                child: Stack(
                  children: [
                    PageView.builder(
                      controller: _pageController,
                      itemCount: _isSomnathTemple ? null : gallery.length,
                      onPageChanged: (idx) => setState(
                        () => _currentIndex =
                            _isSomnathTemple ? idx % gallery.length : idx,
                      ),
                      itemBuilder: (context, index) {
                        final resolvedIdx =
                            _isSomnathTemple ? index % gallery.length : index;
                        final photo = DestinationPhoto(
                          imageUrl: gallery[resolvedIdx].photoUrl,
                          title: gallery[resolvedIdx].caption ??
                              widget.locationName,
                          height: widget.height,
                          borderRadius: 0,
                          fit: (_isSomnathTemple || _isStatueOfUnity)
                              ? BoxFit.contain
                              : BoxFit.cover,
                        );
                        return GestureDetector(
                          onTap: () => openFull(resolvedIdx),
                          child: _isSomnathTemple
                              ? AnimatedBuilder(
                                  animation: _pageController,
                                  builder: (context, child) {
                                    var opacity = 1.0;
                                    if (_pageController
                                        .position.haveDimensions) {
                                      final page = _pageController.page ??
                                          index.toDouble();
                                      final diff = (page - index).abs();
                                      opacity =
                                          (1.0 - (diff * 0.65)).clamp(0.35, 1.0);
                                    }
                                    return Opacity(
                                      opacity: opacity,
                                      child: child,
                                    );
                                  },
                                  child: photo,
                                )
                              : photo,
                        );
                      },
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () => openFull(safeIdx),
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.fullscreen_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${safeIdx + 1} / ${gallery.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (gallery.length > 1) ...[
                      Positioned(
                        left: 8,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _GalleryArrowButton(
                            icon: Icons.chevron_left_rounded,
                            onTap: (_isSomnathTemple || safeIdx > 0)
                                ? () {
                                    _pauseAutoSlide();
                                    _pageController
                                        .previousPage(
                                          duration:
                                              const Duration(milliseconds: 400),
                                          curve: Curves.easeOutCubic,
                                        )
                                        .whenComplete(_resumeAutoSlide);
                                  }
                                : null,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _GalleryArrowButton(
                            icon: Icons.chevron_right_rounded,
                            onTap: (_isSomnathTemple ||
                                    safeIdx < gallery.length - 1)
                                ? () {
                                    _pauseAutoSlide();
                                    _pageController
                                        .nextPage(
                                          duration:
                                              const Duration(milliseconds: 400),
                                          curve: Curves.easeOutCubic,
                                        )
                                        .whenComplete(_resumeAutoSlide);
                                  }
                                : null,
                          ),
                        ),
                      ),
                    ],
                    if (activeImage.attribution != null &&
                        activeImage.attribution!.isNotEmpty)
                      Positioned(
                        bottom: 8,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            activeImage.attribution!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (gallery.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(gallery.length, (i) {
              final active = i == safeIdx;
              return GestureDetector(
                onTap: () {
                  if (_isSomnathTemple) {
                    _pauseAutoSlide();
                    final curPage = (_pageController.hasClients
                            ? (_pageController.page?.round() ??
                                _virtualLoopAnchor)
                            : _virtualLoopAnchor);
                    final delta = i - (curPage % gallery.length);
                    _pageController
                        .animateToPage(
                          curPage + delta,
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOutCubic,
                        )
                        .whenComplete(_resumeAutoSlide);
                  } else {
                    _pageController.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                    );
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _GalleryArrowButton extends StatelessWidget {
  const _GalleryArrowButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return const SizedBox.shrink();
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _NeutralLocationPlaceholder extends StatelessWidget {
  const _NeutralLocationPlaceholder({
    required this.title,
    required this.icon,
    required this.isLoading,
  });

  final String title;
  final IconData icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 76 || constraints.maxWidth < 76;
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFFE8EEF6),
            border: Border.all(color: AppColors.border),
          ),
          padding: EdgeInsets.all(compact ? 4 : 10),
          child: Center(
            child: compact
                ? (isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : Icon(
                        icon,
                        size: 20,
                        color: AppColors.textSecondary,
                      ))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isLoading)
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primary,
                          ),
                        )
                      else
                        Icon(
                          icon,
                          size: 28,
                          color: AppColors.textSecondary,
                        ),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// Compact pill showing status or category tags.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    required this.backgroundColor,
    this.icon,
  });

  final String label;
  final Color color;
  final Color backgroundColor;
  final IconData? icon;

  factory StatusBadge.success(String label, {IconData? icon}) => StatusBadge(
        label: label,
        color: AppColors.success,
        backgroundColor: AppColors.successLight,
        icon: icon,
      );

  factory StatusBadge.danger(String label, {IconData? icon}) => StatusBadge(
        label: label,
        color: AppColors.danger,
        backgroundColor: AppColors.dangerLight,
        icon: icon,
      );

  factory StatusBadge.warning(String label, {IconData? icon}) => StatusBadge(
        label: label,
        color: AppColors.warning,
        backgroundColor: AppColors.warningLight,
        icon: icon,
      );

  factory StatusBadge.primary(String label, {IconData? icon}) => StatusBadge(
        label: label,
        color: AppColors.primary,
        backgroundColor: AppColors.primaryLight,
        icon: icon,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenGalleryViewer extends StatefulWidget {
  const _FullScreenGalleryViewer({
    required this.title,
    required this.images,
    required this.initialIndex,
  });

  final String title;
  final List<LocationImage> images;
  final int initialIndex;

  @override
  State<_FullScreenGalleryViewer> createState() =>
      _FullScreenGalleryViewerState();
}

class _FullScreenGalleryViewerState extends State<_FullScreenGalleryViewer> {
  late final PageController _ctrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.images.length - 1);
    _ctrl = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.images[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              '${_index + 1} of ${widget.images.length}',
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _ctrl,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) {
              final img = widget.images[i];
              return InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(
                  child: DestinationPhoto(
                    imageUrl: img.photoUrl,
                    title: img.caption ?? widget.title,
                    height: double.infinity,
                    width: double.infinity,
                    borderRadius: 0,
                    fit: BoxFit.contain,
                  ),
                ),
              );
            },
          ),
          if (active.attribution != null && active.attribution!.isNotEmpty)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${active.caption ?? widget.title} • ${active.attribution}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
