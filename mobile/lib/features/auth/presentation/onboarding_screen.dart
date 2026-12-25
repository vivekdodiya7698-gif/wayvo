import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/wayvo_logo.dart';
import 'auth_provider.dart';

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.icon,
    required this.title,
    required this.description,
    required this.badge,
  });

  final IconData icon;
  final String title;
  final String description;
  final String badge;
}

/// 6 Onboarding slides specified in Section 4 of implement.txt.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _slides = [
    _OnboardingSlide(
      icon: Icons.public_rounded,
      badge: 'All India Coverage',
      title: 'Explore All India Destinations',
      description:
          'Browse curated landmarks, historical monuments, hill stations, and temples across all 28 states and 8 union territories.',
    ),
    _OnboardingSlide(
      icon: Icons.alt_route_rounded,
      badge: 'Multi-Stop Planner',
      title: 'Plan Multiple Destination Trips',
      description:
          'Build multi-stop itineraries, lock key stops, reorder effortlessly, and optimize road routes automatically.',
    ),
    _OnboardingSlide(
      icon: Icons.wb_sunny_rounded,
      badge: 'Colour-Coded Weather',
      title: 'Check Live Weather',
      description:
          'Spot Cold (Blue), Normal (Green), Hot (Yellow), and Extreme Heat (Orange) conditions at every destination.',
    ),
    _OnboardingSlide(
      icon: Icons.local_gas_station_rounded,
      badge: 'Smart Expense Tools',
      title: 'Calculate Fuel and Travel Costs',
      description:
          'Estimate Petrol, Diesel, CNG, or EV energy expenses per km and per passenger alongside your full trip budget.',
    ),
    _OnboardingSlide(
      icon: Icons.restaurant_rounded,
      badge: 'Highway & Local Dining',
      title: 'Discover Restaurants',
      description:
          'Find family restaurants, dhabas, and vegetarian dining stops directly along your travel route.',
    ),
    _OnboardingSlide(
      icon: Icons.share_location_rounded,
      badge: 'Safety & Sharing',
      title: 'Share Your Live Journey',
      description:
          'Share your current GPS pin or secure live WAYVO tracking link with family via WhatsApp anytime.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const WayvoLogo(height: 30),
                  TextButton(
                    onPressed: () {
                      ref.read(authProvider.notifier).continueAsGuest();
                      context.go('/home');
                    },
                    child: const Text('Skip as Guest'),
                  ),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  onPageChanged: (idx) => setState(() => _page = idx),
                  itemCount: _slides.length,
                  itemBuilder: (context, index) {
                    final s = _slides[index];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 112,
                          height: 112,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryLight,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            s.icon,
                            size: 56,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            s.badge,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          s.title,
                          style: Theme.of(context).textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            s.description,
                            style: Theme.of(context).textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _slides.length,
                  (idx) => AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    height: 8,
                    width: _page == idx ? 22 : 8,
                    decoration: BoxDecoration(
                      color:
                          _page == idx ? AppColors.primary : AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              AppButton(
                label: isLast ? 'Create account / Register' : 'Next',
                onPressed: () {
                  if (isLast) {
                    context.go('/auth?mode=register');
                  } else {
                    _controller.nextPage(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOut,
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Already have an account? Log in',
                variant: AppButtonVariant.outlined,
                onPressed: () => context.go('/auth?mode=login'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
