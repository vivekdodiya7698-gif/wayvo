import '../../../core/services/location_image_service.dart';
import '../../weather/data/weather_model.dart';
import 'destination_model.dart';

/// Curated approved catalog containing the 9 permitted main destinations:
/// 1. Statue of Unity (Ekta Nagar, Gujarat)
/// 3. Somnath Temple (Somnath, Gujarat)
/// 4. Dwarkadhish Temple (Dwarka, Gujarat)
/// 5. Gir National Park (Sasan Gir, Gujarat)
/// 15. Taj Mahal (Agra, Uttar Pradesh)
/// 16. Bet Dwarka (Devbhumi Dwarka, Gujarat)
/// 17. Nageshwar Mahadev Temple (Devbhumi Dwarka, Gujarat)
/// 18. Shivrajpur Beach (Devbhumi Dwarka, Gujarat)
/// 19. Rukmini Mandir (Devbhumi Dwarka, Gujarat)
abstract final class GujaratSampleData {
  static const Set<String> allowedDestinationIds = {
    '1',
    '3',
    '4',
    '5',
    '15',
    '16',
    '17',
    '18',
    '19',
  };

  static bool isPermittedId(String id) => allowedDestinationIds.contains(id);

  static const List<String> allIndianStates = [
    'All States',
    'Gujarat',
    'Uttar Pradesh',
  ];

  static const List<String> allCategories = [
    'All',
    'Historical Places',
    'Religious Places',
    'Beaches',
    'Wildlife Sanctuaries',
    'Famous Tourist Destinations',
  ];

  static const List<Destination> destinations = [
    Destination(
      id: '1',
      name: 'Statue of Unity',
      city: 'Ekta Nagar',
      stateName: 'Gujarat',
      district: 'Narmada',
      address: 'Sardar Sarovar Dam, Ekta Nagar, Gujarat 393151',
      category: 'Famous Tourist Destinations',
      rating: 4.8,
      description:
          'World’s tallest statue (182 m) overlooking the Narmada river and Vindhya–Satpura ranges, featuring a viewing gallery, museum, and Valley of Flowers.',
      imageUrl: 'assets/destinations/statue_of_unity.png',
      photoUrls: [
        'assets/destinations/statue_of_unity.png',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/statue_of_unity.png',
          caption: 'Statue of Unity, Ekta Nagar',
          attribution: 'Statue of Unity',
          isPrimary: true,
          sortOrder: 1,
        ),
      ],
      latitude: 21.8380,
      longitude: 73.7191,
      isIndoor: false,
      openingHours: '08:00 AM – 06:00 PM (Tue–Sun)',
      isClosedToday: false,
      adultPriceInr: 380,
      childPriceInr: 200,
      visitMinutes: 150,
      isPopular: true,
      isFeatured: true,
      history: DestinationHistoryInfo(
        historicalBackground:
            'Built to honour Sardar Vallabhbhai Patel, India’s first Deputy Prime Minister and Home Minister, who united 562 princely states.',
        constructionPeriod: '2013 – 2018',
        importantEvents:
            'Inaugurated on 31 October 2018 on Sardar Patel’s 143rd birth anniversary.',
        architecture:
            '182-metre bronze-clad steel and reinforced concrete structure.',
        culturalSignificance:
            'Symbolizes national integration on Sadhu Bet island.',
        famousFacts: 'Tallest statue in the world, visible from over 7 km away.',
        touristTips:
            'Book viewing gallery slots early; closed on Mondays for maintenance.',
      ),
      weather: DestinationWeather(
        tempC: 31,
        rainChance: 10,
        humidity: 52,
        windKmh: 14,
        cloudCover: 18,
        condition: 'Clear & Pleasant',
        updatedAtLabel: 'Updated 5 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 31,
            rainChance: 10,
            condition: 'Clear',
          ),
        ],
      ),
    ),
    Destination(
      id: '3',
      name: 'Somnath Temple',
      city: 'Somnath',
      stateName: 'Gujarat',
      district: 'Gir Somnath',
      address: 'Prabhas Patan, Somnath, Gujarat 362268',
      category: 'Religious Places',
      rating: 4.9,
      description:
          'First among the twelve sacred Jyotirlinga shrines of Shiva, perched dramatically beside the Arabian Sea.',
      imageUrl: 'assets/destinations/somnath_1.jpg',
      photoUrls: [
        'assets/destinations/somnath_1.jpg',
        'assets/destinations/somnath_2.jpg',
        'assets/destinations/somnath_3.jpg',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/somnath_1.jpg',
          caption: 'Somnath Temple — Main Featured Shrine',
          attribution: 'Somnath Temple',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/somnath_2.jpg',
          caption: 'Somnath Temple — Heritage Complex Courtyard',
          attribution: 'Somnath Temple',
          sortOrder: 2,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/somnath_3.jpg',
          caption: 'Somnath Temple — Sacred Shiva Statue View',
          attribution: 'Somnath Temple',
          sortOrder: 3,
        ),
      ],
      latitude: 20.8880,
      longitude: 70.4012,
      isIndoor: false,
      openingHours: '06:00 AM – 10:00 PM',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 90,
      isPopular: true,
      isFeatured: true,
      history: DestinationHistoryInfo(
        historicalBackground:
            'Revered across centuries as the first of the twelve sacred Jyotirlinga shrines of Lord Shiva on the coast of Prabhas Patan, Somnath.',
        constructionPeriod: 'Ancient Heritage (Rebuilt 1951)',
        importantEvents:
            'Modern Chalukya-style temple consecrated in May 1951.',
        architecture:
            'Kailash Mahameru Prasad sandstone temple crafted by Sompura artisans.',
        culturalSignificance:
            'Major coastal Jyotirlinga pilgrimage site beside Triveni Sangam.',
        famousFacts:
            'The Baan Stambh sea pillar records an uninterrupted line to the South Pole.',
        touristTips:
            'Attend evening Aarti at 7:00 PM; use official lockers for mobile phones.',
      ),
      weather: DestinationWeather(
        tempC: 30,
        rainChance: 15,
        humidity: 64,
        windKmh: 20,
        cloudCover: 22,
        condition: 'Coastal Breeze',
        updatedAtLabel: 'Updated 8 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 30,
            rainChance: 15,
            condition: 'Clear',
          ),
        ],
      ),
    ),
    Destination(
      id: '4',
      name: 'Dwarkadhish Temple',
      city: 'Dwarka',
      stateName: 'Gujarat',
      district: 'Devbhumi Dwarka',
      address: 'Dwarka, Gujarat 361335',
      category: 'Religious Places',
      rating: 4.9,
      description:
          'Ancient Chalukya-style temple dedicated to Lord Krishna, one of the sacred Char Dham pilgrimage sites.',
      imageUrl: 'assets/destinations/dwarka_1_temple.jpg',
      photoUrls: [
        'assets/destinations/dwarka_1_temple.jpg',
        'assets/destinations/dwarka_2_sudarshan_setu_aerial.jpg',
        'assets/destinations/dwarka_3_deity.jpg',
        'assets/destinations/dwarka_4_sudarshan_setu_road.jpg',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/dwarka_1_temple.jpg',
          caption: 'Dwarkadhish Temple (Jagat Mandir) at Sunset',
          attribution: 'Dwarkadhish Temple, Dwarka',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/dwarka_2_sudarshan_setu_aerial.jpg',
          caption: 'Sudarshan Setu (Okha–Beyt Dwarka Signature Bridge) Aerial View',
          attribution: 'Dwarka, Gujarat',
          sortOrder: 2,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/dwarka_3_deity.jpg',
          caption: 'Lord Dwarkadhish Darshan — Sacred Shrine',
          attribution: 'Dwarkadhish Temple, Dwarka',
          sortOrder: 3,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/dwarka_4_sudarshan_setu_road.jpg',
          caption: 'Sudarshan Setu Bridge Roadway & Morpankh Pylon, Dwarka',
          attribution: 'Dwarka, Gujarat',
          sortOrder: 4,
        ),
      ],
      latitude: 22.2376,
      longitude: 68.9674,
      isIndoor: false,
      openingHours: '06:30 AM – 09:30 PM',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 90,
      isPopular: true,
      isFeatured: true,
      nearbyDestinationIds: ['19', '18', '17', '16'],
      history: DestinationHistoryInfo(
        historicalBackground:
            'Dedicated to Lord Krishna as Dwarkadhish (King of Dwarka), revered as one of the four sacred Char Dham pilgrimage shrines.',
        constructionPeriod: '15th – 16th Century',
        importantEvents:
            'The flag atop the shikhar is hoisted five times daily in a centuries-old ritual.',
        architecture:
            'Five-storeyed limestone structure supported by 72 carved pillars and a 78-metre spire.',
        culturalSignificance:
            'Major Vaishnavite pilgrimage centre at the confluence of the Gomti River and Arabian Sea.',
        famousFacts:
            'Pilgrims enter through Swarga Dwar and exit via Moksha Dwar.',
        touristTips:
            'Dress modestly; afternoon temple closure occurs from 1:00 PM to 5:00 PM.',
      ),
      weather: DestinationWeather(
        tempC: 29,
        rainChance: 10,
        humidity: 60,
        windKmh: 18,
        cloudCover: 15,
        condition: 'Coastal Sunny',
        updatedAtLabel: 'Updated 6 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 29,
            rainChance: 10,
            condition: 'Sunny',
          ),
        ],
      ),
    ),
    Destination(
      id: '5',
      name: 'Gir National Park',
      city: 'Sasan Gir',
      stateName: 'Gujarat',
      district: 'Junagadh',
      address: 'Sasan Gir, Junagadh, Gujarat 362135',
      category: 'Wildlife Sanctuaries',
      rating: 4.7,
      description:
          'The only natural habitat of the wild Asiatic Lion across dry deciduous forests and savannahs.',
      imageUrl: 'assets/destinations/gir_1_lion.jpg',
      photoUrls: [
        'assets/destinations/gir_1_lion.jpg',
        'assets/destinations/gir_2_safari.jpg',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/gir_1_lion.jpg',
          caption: 'Asiatic Lion — Gir National Park',
          attribution: 'Gir National Park',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/gir_2_safari.jpg',
          caption: 'Lion Safari Jeep — Gir National Park',
          attribution: 'Gir National Park',
          sortOrder: 2,
        ),
      ],
      latitude: 21.1243,
      longitude: 70.8240,
      isIndoor: false,
      openingHours: '06:00 AM – 05:30 PM (Closed Monsoons)',
      isClosedToday: false,
      adultPriceInr: 800,
      childPriceInr: 400,
      visitMinutes: 180,
      isPopular: true,
      isFeatured: true,
      history: DestinationHistoryInfo(
        historicalBackground:
            'Established as a sanctuary in 1965 and upgraded to a national park in 1975 to protect the last wild Asiatic Lions.',
        constructionPeriod: 'Sanctuary 1965 · National Park 1975',
        importantEvents:
            'Conservation turnaround helped Asiatic Lion numbers grow past 670.',
        architecture:
            'Dry deciduous teak forest, hilly grasslands, and seven seasonal rivers.',
        culturalSignificance:
            'Celebrated coexistence between Maldhari pastoral communities and wildlife.',
        famousFacts: 'Only natural home of free-ranging Asiatic Lions outside Africa.',
        touristTips:
            'Book online permits at girlion.gujarat.gov.in; core zone closes mid-June to mid-October.',
      ),
      weather: DestinationWeather(
        tempC: 30,
        rainChance: 10,
        humidity: 48,
        windKmh: 12,
        cloudCover: 14,
        condition: 'Warm & Dry',
        updatedAtLabel: 'Updated 6 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 30,
            rainChance: 10,
            condition: 'Clear',
          ),
        ],
      ),
    ),
    Destination(
      id: '15',
      name: 'Taj Mahal',
      city: 'Agra',
      stateName: 'Uttar Pradesh',
      district: 'Agra',
      address: 'Dharmapuri, Forest Colony, Tajganj, Agra, UP 282001',
      category: 'Historical Places',
      rating: 4.9,
      description:
          'UNESCO ivory-white marble mausoleum on the Yamuna river bank built by Emperor Shah Jahan, celebrated worldwide for Mughal architecture.',
      imageUrl:
          'https://images.unsplash.com/photo-1564507592333-c60657eea523?auto=format&fit=crop&w=900&q=80',
      photoUrls: [
        'https://images.unsplash.com/photo-1564507592333-c60657eea523?auto=format&fit=crop&w=900&q=80',
        'https://images.unsplash.com/photo-1548013146-72479768bada?auto=format&fit=crop&w=900&q=80',
      ],
      photos: [
        LocationImage(
          photoUrl:
              'https://images.unsplash.com/photo-1564507592333-c60657eea523?auto=format&fit=crop&w=900&q=80',
          caption: 'Taj Mahal, Agra',
          attribution: 'Unsplash License',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl:
              'https://images.unsplash.com/photo-1548013146-72479768bada?auto=format&fit=crop&w=900&q=80',
          caption: 'Taj Mahal Gardens & Reflections',
          attribution: 'Unsplash License',
          sortOrder: 2,
        ),
      ],
      latitude: 27.1751,
      longitude: 78.0421,
      isIndoor: false,
      openingHours: '06:00 AM – 06:30 PM (Closed Fri)',
      isClosedToday: false,
      adultPriceInr: 50,
      childPriceInr: 0,
      visitMinutes: 150,
      isPopular: true,
      isFeatured: true,
      history: DestinationHistoryInfo(
        historicalBackground:
            'Commissioned by Mughal Emperor Shah Jahan in memory of Mumtaz Mahal on the southern bank of the Yamuna River.',
        constructionPeriod: '1632 – 1653 CE',
        importantEvents: 'Designated a UNESCO World Heritage Site in 1983.',
        architecture:
            'Symmetrical Indo-Islamic Mughal tomb crafted from translucent Makrana marble inlaid with pietra dura.',
        culturalSignificance:
            'Pinnacle of Mughal craftsmanship blending Persian, Timurid, and Indian styles.',
        famousFacts:
            'Four outer minarets tilt slightly outward to protect the main tomb.',
        touristTips:
            'Closed on Fridays; sunrise entry offers cooler temperatures and softer light.',
      ),
      weather: DestinationWeather(
        tempC: 28,
        rainChance: 10,
        humidity: 46,
        windKmh: 12,
        cloudCover: 12,
        condition: 'Clear Sky',
        updatedAtLabel: 'Updated 6 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 28,
            rainChance: 10,
            condition: 'Sunny',
          ),
        ],
      ),
    ),
    Destination(
      id: '16',
      name: 'Bet Dwarka',
      city: 'Dwarka',
      stateName: 'Gujarat',
      district: 'Devbhumi Dwarka',
      address:
          'Bet Dwarka Island (Beyt Shankhodhar), Near Okha, Devbhumi Dwarka, Gujarat 361350',
      category: 'Religious Places',
      rating: 4.8,
      description:
          'Sacred island in the Gulf of Kutch believed to be the residential abode of Lord Krishna, connected via Sudarshan Setu (2.32 km) and Okha Jetty ferries.',
      imageUrl: 'assets/destinations/bet_dwarka_1_entrance.jpg',
      photoUrls: [
        'assets/destinations/bet_dwarka_1_entrance.jpg',
        'assets/destinations/bet_dwarka_2_facade.jpg',
        'assets/destinations/bet_dwarka_3_route_map.jpg',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/bet_dwarka_1_entrance.jpg',
          caption: 'Bet Dwarka — Shri Sone Ki Dwarka Pavan Dham Main Entrance',
          attribution: 'User Upload — Bet Dwarka (Image 3)',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/bet_dwarka_2_facade.jpg',
          caption: 'Bet Dwarka — Golden Temple Entrance Facade & Krishna Motif',
          attribution: 'User Upload — Bet Dwarka (Image 1)',
          sortOrder: 2,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/bet_dwarka_3_route_map.jpg',
          caption: 'Dwarka Pilgrimage Route Map highlighting Bet Dwarka & Nearby Shrines',
          attribution: 'User Upload — Bet Dwarka (Image 2)',
          sortOrder: 3,
        ),
      ],
      latitude: 22.4494,
      longitude: 69.1172,
      isIndoor: false,
      openingHours: '06:30 AM – 12:30 PM, 05:00 PM – 09:00 PM',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 150,
      isPopular: true,
      isFeatured: true,
      nearbyDestinationIds: ['17', '18', '4', '19'],
      history: DestinationHistoryInfo(
        historicalBackground:
            'Revered as Beyt Shankhodhar, the residential palace of Lord Krishna during his rule over ancient Dwaraka.',
        constructionPeriod: 'Ancient origins; present shrines expanded 15th–19th centuries',
        importantEvents:
            'Connected by India’s longest cable-stayed bridge, Sudarshan Setu (2.32 km), inaugurated in February 2024.',
        architecture:
            'Coastal Vaishnavite shrine complex with golden-toned entrance gateways and compact island lanes.',
        culturalSignificance:
            'Essential stop of the Dwarka pilgrimage circuit linked to the Krishna–Sudama legend.',
        famousFacts:
            'Toll-free road access via Sudarshan Setu (24/7) plus optional 20–25 min Okha Jetty ferry.',
        touristTips:
            'Midday temple break is 12:30 PM – 5:00 PM; carry water and dress modestly.',
      ),
      weather: DestinationWeather(
        tempC: 29,
        rainChance: 10,
        humidity: 66,
        windKmh: 18,
        cloudCover: 18,
        condition: 'Coastal Breeze',
        updatedAtLabel: 'Updated 5 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 29,
            rainChance: 10,
            condition: 'Breezy',
          ),
        ],
      ),
    ),
    Destination(
      id: '17',
      name: 'Nageshwar Mahadev Temple',
      city: 'Dwarka',
      stateName: 'Gujarat',
      district: 'Devbhumi Dwarka',
      address:
          'Daarukavanam, Dwarka–Okha Highway, Devbhumi Dwarka, Gujarat 361335',
      category: 'Religious Places',
      rating: 4.9,
      description:
          'One of the twelve traditionally recognized sacred Jyotirlingas of Lord Shiva, featuring a subterranean sanctum and iconic 25-metre seated Lord Shiva statue.',
      imageUrl: 'assets/destinations/nageshwar_1_statue.jpg',
      photoUrls: [
        'assets/destinations/nageshwar_1_statue.jpg',
        'assets/destinations/nageshwar_2_jyotirlinga.jpg',
        'assets/destinations/nageshwar_3_temple.jpg',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/nageshwar_1_statue.jpg',
          caption: 'Nageshwar Mahadev — Iconic 25-metre Seated Lord Shiva Statue',
          attribution: 'User Upload — Nageshwar Mahadev (Image 4)',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/nageshwar_2_jyotirlinga.jpg',
          caption: 'Nageshwar Jyotirlinga — Sacred Decorated Shivling & Trishul',
          attribution: 'User Upload — Nageshwar Mahadev (Image 5)',
          sortOrder: 2,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/nageshwar_3_temple.jpg',
          caption: 'Nageshwar Mahadev Temple — Complex Exterior & Nagara Architecture',
          attribution: 'User Upload — Nageshwar Mahadev (Image 6)',
          sortOrder: 3,
        ),
      ],
      latitude: 22.3359,
      longitude: 69.0869,
      isIndoor: false,
      openingHours: '06:00 AM – 12:30 PM, 05:00 PM – 09:30 PM',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 90,
      isPopular: true,
      isFeatured: true,
      nearbyDestinationIds: ['16', '18', '4', '19'],
      history: DestinationHistoryInfo(
        historicalBackground:
            'Located in ancient Daarukavanam, cited in the Shiva Purana as one of the twelve sacred Jyotirlingas protecting devotee Supriya.',
        constructionPeriod: 'Ancient Jyotirlinga tradition; modern complex rebuilt late 20th century',
        importantEvents:
            'Major gatherings during Maha Shivaratri and Shravan Mondays with morning Rudrabhishek and ~7:00 PM evening Aarti.',
        architecture:
            'Crimson-and-cream Nagara temple tower, underground garbhagriha, and towering 25 m (85 ft) seated Shiva statue.',
        culturalSignificance:
            'Key Shaivite pilgrimage landmark in Saurashtra alongside Somnath Jyotirlinga.',
        famousFacts:
            'Features a rare south-facing main deity posture and is free for general darshan.',
        touristTips:
            'Inner sanctum photography is restricted; closed midday 12:30 PM – 5:00 PM.',
      ),
      weather: DestinationWeather(
        tempC: 30,
        rainChance: 8,
        humidity: 60,
        windKmh: 16,
        cloudCover: 14,
        condition: 'Sunny & Warm',
        updatedAtLabel: 'Updated 5 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 30,
            rainChance: 8,
            condition: 'Clear',
          ),
        ],
      ),
    ),
    Destination(
      id: '18',
      name: 'Shivrajpur Beach',
      city: 'Dwarka',
      stateName: 'Gujarat',
      district: 'Devbhumi Dwarka',
      address:
          'Shivrajpur, Dwarka–Okha Coastal Highway, Devbhumi Dwarka, Gujarat 361335',
      category: 'Beaches',
      rating: 4.8,
      description:
          'Internationally acclaimed Blue Flag certified beach near Dwarka with turquoise Arabian Sea waters, white sands, lifeguards, and approved water sports.',
      imageUrl: 'assets/destinations/shivrajpur_1_aerial.jpg',
      photoUrls: [
        'assets/destinations/shivrajpur_1_aerial.jpg',
        'assets/destinations/shivrajpur_2_activities.jpg',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/shivrajpur_1_aerial.jpg',
          caption: 'Shivrajpur Beach — Aerial View of Blue Flag Certified Coastline & Turquoise Water',
          attribution: 'User Upload — Shivrajpur Beach (Image 7)',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/shivrajpur_2_activities.jpg',
          caption: 'Shivrajpur Beach — Shoreline & Approved Water Sports Zone',
          attribution: 'User Upload — Shivrajpur Beach (Image 8)',
          sortOrder: 2,
        ),
      ],
      latitude: 22.3360,
      longitude: 68.9480,
      isIndoor: false,
      openingHours: '08:00 AM – 07:00 PM',
      isClosedToday: false,
      adultPriceInr: 30,
      childPriceInr: 30,
      visitMinutes: 150,
      isPopular: true,
      isFeatured: true,
      nearbyDestinationIds: ['17', '4', '19', '16'],
      history: DestinationHistoryInfo(
        historicalBackground:
            'A tranquil Saurashtra shoreline evolved into one of India’s flagship eco-certified beaches.',
        constructionPeriod: 'Blue Flag certified by FEE (Denmark) in 2020',
        importantEvents:
            'Awarded Blue Flag status meeting 33 global environmental, safety, water-quality, and accessibility standards.',
        architecture:
            'Solar-powered eco-infrastructure, accessible boardwalks, watchtowers, showers, and zoned swimming & water-sport corridors.',
        culturalSignificance:
            'Blends sustainable coastal recreation with Devbhumi Dwarka’s pilgrimage circuit.',
        famousFacts:
            'Clear turquoise waters, dramatic Arabian Sea sunsets, and seasonal morning dolphin sightings.',
        touristTips:
            'Entry ~₹30/person; swim only inside buoy-marked lifeguard zones and follow no-plastic rules.',
      ),
      weather: DestinationWeather(
        tempC: 28,
        rainChance: 10,
        humidity: 70,
        windKmh: 19,
        cloudCover: 16,
        condition: 'Clear & Breezy',
        updatedAtLabel: 'Updated 5 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 28,
            rainChance: 10,
            condition: 'Breezy',
          ),
        ],
      ),
    ),
    Destination(
      id: '19',
      name: 'Rukmini Mandir',
      city: 'Dwarka',
      stateName: 'Gujarat',
      district: 'Devbhumi Dwarka',
      address:
          'Rukmini Devi Temple Road, ~2 km Northeast of Dwarkadhish Temple, Dwarka, Gujarat 361335',
      category: 'Religious Places',
      rating: 4.8,
      description:
          'Carved 12th-century Nagara-style temple dedicated to Goddess Rukmini, chief queen of Lord Krishna, famous for its sculptures and Jal Daan tradition.',
      imageUrl: 'assets/destinations/rukmini_1_exterior.jpg',
      photoUrls: [
        'assets/destinations/rukmini_1_exterior.jpg',
        'assets/destinations/rukmini_2_view.jpg',
        'assets/destinations/rukmini_3_deity.jpg',
      ],
      photos: [
        LocationImage(
          photoUrl: 'assets/destinations/rukmini_1_exterior.jpg',
          caption: 'Rukmini Devi Mandir — Carved 12th-Century Sandstone Exterior & Shikhar',
          attribution: 'User Upload — Rukmini Mandir (Image 9)',
          isPrimary: true,
          sortOrder: 1,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/rukmini_2_view.jpg',
          caption: 'Rukmini Devi Mandir — Coastal Approach & Scenic Temple Profile',
          attribution: 'User Upload — Rukmini Mandir (Image 10)',
          sortOrder: 2,
        ),
        LocationImage(
          photoUrl: 'assets/destinations/rukmini_3_deity.jpg',
          caption: 'Rukmini Devi Mandir — Sanctum Darshan of Goddess Rukmini',
          attribution: 'User Upload — Rukmini Mandir (Image 11)',
          sortOrder: 3,
        ),
      ],
      latitude: 22.2564,
      longitude: 68.9673,
      isIndoor: false,
      openingHours: '06:30 AM – 12:30 PM, 05:00 PM – 09:00 PM',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 60,
      isPopular: true,
      isFeatured: true,
      nearbyDestinationIds: ['4', '18', '17', '16'],
      history: DestinationHistoryInfo(
        historicalBackground:
            'Dedicated to Goddess Rukmini (incarnation of Lakshmi), located ~2 km northeast of Dwarkadhish Temple.',
        constructionPeriod: '12th Century CE',
        importantEvents:
            'Rooted in the Puranic legend of Sage Durvasa explaining the separate shrine and the sacred Jal Daan water-offering ritual.',
        architecture:
            'Nagara-style sculpted shikhara paired with a domed mandapa and carved narathara/gajathara plinth friezes.',
        culturalSignificance:
            'Local tradition holds that a Dwarka pilgrimage is complete only after offering prayers here.',
        famousFacts:
            'Houses a four-armed marble idol of Goddess Rukmini; morning Aarti ~9:00 AM, evening Aarti ~6:30 PM.',
        touristTips:
            'Free entry; closed midday 12:30 PM – 5:00 PM; avoid touching ancient sandstone carvings.',
      ),
      weather: DestinationWeather(
        tempC: 29,
        rainChance: 10,
        humidity: 62,
        windKmh: 15,
        cloudCover: 14,
        condition: 'Clear & Pleasant',
        updatedAtLabel: 'Updated 5 mins ago',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: 29,
            rainChance: 10,
            condition: 'Clear',
          ),
        ],
      ),
    ),
  ];
}
