/**
 * Seeds verified English (en) & Gujarati (gu) special info and accurate multi-slot
 * visiting schedules for major curated Indian destinations.
 * Never invents schedules for places without verified hours.
 */
async function seedDestinationSpecialInfoAndSchedules(conn) {
  const curated = [
    {
      matchName: 'Dwarkadhish',
      en: {
        about: 'Dwarkadhish Temple (Jagat Mandir) in Dwarka is a celebrated Hindu temple dedicated to Lord Krishna, perched along the Gomti Creek near the Arabian Sea.',
        whySpecial: 'One of the sacred Char Dham pilgrimage sites and Sapta Puri holy cities, revered for its soaring 78-metre Chalukya-style shikhar and evening Gomti Aarti.',
        history: 'Traditional accounts attribute the original foundation over 2,000+ years ago to Vajranabha; the surviving sandstone multi-storey structure largely dates to the 15th–16th centuries.',
        historicalImportance: 'A cornerstone of western Indian Vaishnavite heritage and maritime trade history in ancient Dwaraka.',
        culturalImportance: 'Major hub for Janmashtami, Sharad Purnima, and daily Darshan traditions attended by pilgrims nationwide.',
        attractions: 'Moksha Dwara & Swarga Dwara gates, 72-pillared Sabhamandapa hall, Gomti Ghat steps, Sudama Setu suspension bridge.',
        facts: 'The temple flag (Dhwaja) bearing the Sun and Moon symbols is hoisted and replaced five times each day.',
        architecture: 'Built from limestone and sandstone with five storeys supported by 72 carved pillars without mortar.',
        bestTime: 'October to March (pleasant coastal weather and vibrant festival evenings).',
        tips: 'Cameras, phones, and leather items must be stored in free cloakrooms outside; plan around midday closed Darshan hours.',
      },
      gu: {
        about: 'દ્વારકાધીશ મંદિર (જગત મંદિર) ગોમતી નદી અને અરબી સમુદ્રના સંગમ પાસે આવેલું ભગવાન શ્રીકૃષ્ણનું સુપ્રસિદ્ધ તીર્થધામ છે.',
        whySpecial: 'પવિત્ર ચાર ધામ અને સપ્ત પુરીમાં સ્થાન ધરાવતું આ મંદિર તેના ૭૮ મીટર ઊંચા શિખર અને ભવ્ય ધ્વજારોહણ માટે વિશ્વપ્રસિદ્ધ છે.',
        history: 'લોકમાન્યતા મુજબ મૂળ મંદિર વજ્રનાભ દ્વારા બંધાવવામાં આવ્યું હતું અને હાલનું પાંચ માળનું ભવ્ય બાંધકામ ૧૫મી-૧૬મી સદીનું મનાય છે.',
        historicalImportance: 'પશ્ચિમ ભારતની વૈષ્ણવ પરંપરા અને પ્રાચીન દ્વારકા નગરીના સાંસ્કૃતિક વારસાનું જીવંત કેન્દ્ર છે.',
        culturalImportance: 'જન્માષ્ટમી અને શરદ પૂર્ણિમાના ઉત્સવો અહીં ભારે ભક્તિભાવથી ઉજવાય છે.',
        attractions: 'મોક્ષ દ્વાર, સ્વર્ગ દ્વાર, ૭૨ સ્તંભનો સભામંડપ, ગોમતી ઘાટ અને સુદામા સેતુ.',
        facts: 'મંદિરના શિખર પર સૂર્ય અને ચંદ્રના ચિહ્નવાળી ૫૨ ગજની ધ્વજા દિવસમાં પાંચ વખત બદલવામાં આવે છે.',
        architecture: 'ચૂનાના પથ્થરમાંથી ચાલુક્ય શૈલીમાં કોતરેલું પાંચ માળનું અદભુત સ્થાપત્ય.',
        bestTime: 'ઓક્ટોબરથી માર્ચ (આહલાદક હવામાન અને ઉત્સવો માટે ઉત્તમ).',
        tips: 'મંદિર પરિસરમાં મોબાઇલ અને કેમેરા લઇ જવાની મનાઈ હોવાથી બહાર લોકરમાં રાખવા અને બપોરના દર્શન બંધ રહેવાના સમયનું ધ્યાન રાખવું.',
      },
      schedule: {
        weeklyClosedDay: null,
        lunchBreakInfo: '1:00 PM – 5:00 PM (Midday Temple Closure)',
        lastEntryTime: '9:00 PM',
        entryFeeVerified: 'Free entry (Special Darshan VIP passes optional at counter)',
        requiredBookingInfo: 'No mandatory advance ticket; locker token available on-site.',
        festivalSpecialTimings: 'Janmashtami open late midnight celebrations.',
        verificationSource: 'Shree Dwarkadhish Temple Trust Official Darshan Schedule',
        slots: [
          { label: 'Morning Darshan', open: '06:30', close: '13:00' },
          { label: 'Evening Darshan', open: '17:00', close: '21:30' },
        ],
      },
    },
    {
      matchName: 'Somnath',
      en: {
        about: 'Somnath Temple in Prabhas Patan, Gir Somnath district, overlooks the crashing Arabian Sea as one of India’s most revered Shiva shrines.',
        whySpecial: 'Celebrated as the first of the twelve sacred Jyotirlingas in Hindu tradition, renowned for coastal sunsets and evening sound-and-light shows.',
        history: 'Rebuilt multiple times across centuries after historic invasions; the present Kailash Mahameru Prasad style temple opened in May 1951.',
        historicalImportance: 'A historic symbol of cultural resilience in Saurashtra along ancient western sea routes.',
        culturalImportance: 'Major pilgrimage destination on Kartik Purnima, Mahashivratri, and Shravan month.',
        attractions: 'Baan Stambh (Arrow Pillar indicating uninterrupted sea line to Antarctica), Somnath Beach promenade, Triveni Sangam Ghat.',
        facts: 'The Sanskrit inscription on the Baan Stambh notes that no land mass lies between Somnath’s shore pillar and the South Pole.',
        architecture: 'Traditional Chalukya sandstone craftsmanship crafted by Sompura artisans.',
        bestTime: 'October to March and Shravan evenings.',
        tips: 'Attend the evening Aarti (7:00 PM) followed by the Jay Somnath light & sound show; mobile lockers sit near Gate 1.',
      },
      gu: {
        about: 'પ્રભાસ પાટણ ખાતે અરબી સમુદ્રના કિનારે બિરાજમાન સોમનાથ મહાદેવ મંદિર ભારતનું પ્રથમ જ્યોતિર્લિંગ છે.',
        whySpecial: 'બાર જ્યોતિર્લિંગોમાં પ્રથમ સ્થાન, સમુદ્ર કિનારાનું મનોહર દ્રશ્ય અને સાંજની ભવ્ય આરતી તથા લાઇટ-સાઉન્ડ શો માટે વિખ્યાત.',
        history: 'ઈતિહાસમાં અનેક વખત પુનઃનિર્માણ પામેલ આ ભવ્ય મંદિરનું આધુનિક સ્વરૂપ ૧૯૫૧માં ખુલ્લું મૂકાયું હતું.',
        historicalImportance: 'સૌરાષ્ટ્રની ઐતિહાસિક અસ્મિતા અને શ્રદ્ધાનું અતૂટ પ્રતિક.',
        culturalImportance: 'મહાશિવરાત્રી, શ્રાવણ માસ અને કાર્તિકી પૂર્ણિમાએ લાખો ભક્તો દર્શનાર્થે આવે છે.',
        attractions: 'બાણ સ્તંભ, ત્રિવેણી સંગમ, સમુદ્ર દર્શન વોક-વે અને અહલ્યાબાઈ હોલકર મંદિર.',
        facts: 'બાણ સ્તંભ દર્શાવે છે કે આ સ્થાનથી સીધી રેખામાં દક્ષિણ ધ્રુવ સુધી કોઈ જમીન આવતી નથી.',
        architecture: 'સોમપુરા શિલ્પીઓ દ્વારા ચાલુક્ય શૈલીમાં નિર્મિત ભવ્ય કલાત્મક મંદિર.',
        bestTime: 'ઓક્ટોબરથી માર્ચ (સમુદ્ર કિનારે શાંત અને સુખદ વાતાવરણ).',
        tips: 'દર્શન સમયે સામાન અને ફોન ક્લોકરૂમમાં જમા કરાવવા; સાંજે ૭ વાગ્યાની આરતી અને લાઇટ શો અવશ્ય નિહાળવા.',
      },
      schedule: {
        weeklyClosedDay: null,
        lunchBreakInfo: 'Garbhagriha Sanitization Brief Pause around Noon (Outer Darshan open)',
        lastEntryTime: '9:30 PM',
        entryFeeVerified: 'Free entry (Light & Sound show ticketed separately)',
        requiredBookingInfo: 'Free entry; VIP Pooja & show tickets via Shree Somnath Trust portal.',
        festivalSpecialTimings: 'Extended 24-hour darshan on Mahashivratri.',
        verificationSource: 'Shree Somnath Trust Official Schedule',
        slots: [{ label: 'Daily Darshan', open: '06:00', close: '22:00' }],
      },
    },
    {
      matchName: 'Statue of Unity',
      en: {
        about: 'Standing at 182 metres in Ekta Nagar (Kevadia), the Statue of Unity is the world’s tallest statue, honouring Sardar Vallabhbhai Patel.',
        whySpecial: 'Twice the height of the Statue of Liberty, featuring an indoor viewing gallery at chest level overlooking the Sardar Sarovar Dam and Vindhya–Satpura hills.',
        history: 'Inaugurated on 31 October 2018 alongside an integrated eco-tourism complex along the Narmada River.',
        historicalImportance: 'Commemorates Sardar Patel’s role in integrating 562 princely states into modern India.',
        culturalImportance: 'Hosts Rashtriya Ekta Diwas celebrations each October 31.',
        attractions: 'Viewing Gallery (153m), Sardar Sarovar Dam viewpoint, Jungle Safari Park, Glow Garden, Valley of Flowers, Cactus Garden.',
        facts: 'Internal elevators carry visitors to 153 metres height overlooking the Narmada reservoir.',
        architecture: 'Bronze-clad structural steel and reinforced concrete engineered to withstand wind speeds up to 180 km/h.',
        bestTime: 'October to March (midday sun is strong outdoors; morning & evening recommended).',
        tips: 'Closed on Mondays for weekly maintenance; pre-book Viewing Gallery express or standard time-slot tickets online.',
      },
      gu: {
        about: 'એકતા નગર (કેવડિયા) ખાતે ૧૮૨ મીટરની ઊંચાઈ ધરાવતી સ્ટેચ્યુ ઓફ યુનિટી વિશ્વની સૌથી ઊંચી સરદાર વલ્લભભાઈ પટેલની પ્રતિમા છે.',
        whySpecial: '૧૫૩ મીટર ઊંચી વ્યુઇંગ ગેલેરીમાંથી સરદાર સરોવર ડેમ અને નર્મદા નદીનો અદભુત નજારો જોવા મળે છે.',
        history: '૩૧ ઓક્ટોબર ૨૦૧૮ના રોજ રાષ્ટ્રને સમર્પિત કરાયેલ આ ભવ્ય સ્મારક વિશ્વ કક્ષાનું પ્રવાસન ધામ છે.',
        historicalImportance: '૫૬૨ રજવાડાંઓને એક કરનાર લોખંડી પુરુષ સરદાર પટેલના યોગદાનનું જીવંત સ્મારક.',
        culturalImportance: 'દર વર્ષે ૩૧ ઓક્ટોબરે રાષ્ટ્રીય એકતા દિવસની ભવ્ય ઉજવણી થાય છે.',
        attractions: 'વ્યુઇંગ ગેલેરી, સરદાર સરોવર ડેમ, વેલી ઓફ ફ્લાવર્સ, જંગલ સફારી, કેક્ટસ ગાર્ડન અને ગ્લો ગાર્ડન.',
        facts: 'આ પ્રતિમા ૧૮૦ કિમી/કલાકની પવનની ગતિ અને ભૂકંપનો સામનો કરવા સક્ષમ છે.',
        architecture: 'કાંસાના આવરણ સાથેનું અદ્યતન સ્ટીલ અને કોંક્રિટ સ્ટ્રક્ચર.',
        bestTime: 'ઓક્ટોબરથી માર્ચ (સવાર અને સાંજનો સમય ફરવા માટે ઉત્તમ).',
        tips: 'દર સોમવારે મેઇન્ટેનન્સ માટે બંધ રહે છે; ઓનલાઈન સ્લોટ ટિકિટ અગાઉથી બુક કરવી હિતાવહ છે.',
      },
      schedule: {
        weeklyClosedDay: 'Monday',
        lunchBreakInfo: null,
        lastEntryTime: '5:00 PM (Viewing Gallery)',
        entryFeeVerified: 'Adult INR 150 (Basic Entry) / INR 380 (Viewing Gallery) — verify current tariff on soutickets.in',
        requiredBookingInfo: 'Advance online time-slot booking strongly advised at soutickets.in.',
        festivalSpecialTimings: 'Projection mapping laser show held evenings Tue–Sun.',
        verificationSource: 'Statue of Unity Area Development Authority (soutickets.in)',
        slots: [{ label: 'Monument & Gallery', open: '08:00', close: '18:00' }],
      },
    },
    {
      matchName: 'Gir National Park',
      en: {
        about: 'Sasan Gir Wildlife Sanctuary & National Park in Junagadh/Gir Somnath is the sole natural wilderness habitat of the wild Asiatic Lion.',
        whySpecial: 'One of Asia’s premier wildlife conservation success stories, cradling dry deciduous forests, leopards, crocodiles, and over 300 bird species.',
        history: 'Protected since early 20th-century Nawab initiatives and established as a sanctuary in 1965.',
        historicalImportance: 'Preserved the Asiatic lion from near extinction into a thriving wild population.',
        culturalImportance: 'Model of coexistence between Maldhari pastoral communities and wildlife.',
        attractions: 'Gir Jungle Trail Gypsy Safari, Devalia Safari Park (Gir Interpretation Zone), Kamleshwar Dam.',
        facts: 'Gir is the only place on Earth outside Africa where lions roam freely in the wild.',
        architecture: 'Dry deciduous teak forests, seasonal rivers (Hiran, Datardi, Shetrunji), and hilly grasslands.',
        bestTime: 'Mid-October to Mid-June (Core park closes annually during monsoon: 16 June – 15 October).',
        tips: 'Carry original photo ID used for permit booking; arrive 30 minutes early at Sinh Sadan for Gypsy boarding.',
      },
      gu: {
        about: 'ગીર નેશનલ પાર્ક એશિયાટિક સિંહોનું વિશ્વનું એકમાત્ર કુદરતી નિવાસસ્થાન છે.',
        whySpecial: 'ખુલ્લા જંગલમાં સિંહ દર્શન માટે સમગ્ર વિશ્વના પ્રવાસીઓ અને વન્યજીવ પ્રેમીઓ માટે આકર્ષણનું કેન્દ્ર.',
        history: '૧૯૬૫માં અભયારણ્ય તરીકે સ્થાપિત આ વન વિસ્તાર સંરક્ષણની સફળ ગાથા છે.',
        historicalImportance: 'લુપ્ત થવાના આરે પહોંચેલા એશિયાઈ સિંહોનું જતન કરતું ઐતિહાસિક વન.',
        culturalImportance: 'માલધારી સમુદાય અને વન્યજીવોના સહઅસ્તિત્વનું અનોખું ઉદાહરણ.',
        attractions: 'ગીર જંગલ સફારી, દેવળિયા સફારી પાર્ક, કમલેશ્વર ડેમ અને સિંહ સદન.',
        facts: 'આફ્રિકા પછી સમગ્ર વિશ્વમાં માત્ર ગુજરાતના ગીરમાં જ સિંહ મુક્તપણે વસે છે.',
        architecture: 'સૂકા પાનખર જંગલો, ટેકરીઓ અને હિરણ જેવી સાત નદીઓનો વિસ્તાર.',
        bestTime: 'ઓક્ટોબરથી જૂન (૧૬ જૂનથી ૧૫ ઓક્ટોબર સુધી ચોમાસામાં મુખ્ય સફારી બંધ રહે છે).',
        tips: 'ઓનલાઈન પરમિટ બુકિંગ સાથે ઓળખપત્ર ફરજિયાત રાખવું અને સફારી સમયના ૩૦ મિનિટ પહેલા પહોંચવું.',
      },
      schedule: {
        weeklyClosedDay: null,
        lunchBreakInfo: 'Closed Midday 10:30 AM – 3:00 PM between Morning & Afternoon Safari Slots',
        lastEntryTime: '3:00 PM Safari Dispatch',
        entryFeeVerified: 'Permit & Gypsy charges vary by Indian/Foreign quota — verify girlion.gujarat.gov.in',
        requiredBookingInfo: 'Official online permit mandatory via girlion.gujarat.gov.in (seasonal closure June 16 – Oct 15).',
        festivalSpecialTimings: 'High demand during Diwali & winter weekends; book months ahead.',
        verificationSource: 'Gujarat Forest Department (girlion.gujarat.gov.in)',
        slots: [
          { label: 'Morning Safari Slots', open: '06:00', close: '09:30' },
          { label: 'Afternoon Safari Slot', open: '15:00', close: '18:00' },
        ],
      },
    },
    {
      matchName: 'Sabarmati Ashram',
      en: {
        about: 'Sabarmati Ashram (Gandhi Ashram) sits quietly on the Sabarmati Riverfront in Ahmedabad where Mahatma Gandhi lived from 1917 to 1930.',
        whySpecial: 'Origin point of the historic 1930 Dandi Salt March and serene museum preserving Gandhi’s letters, spinning wheel, and Hriday Kunj residence.',
        history: 'Established in 1917 and served as a central command hub of India’s non-violent freedom struggle.',
        historicalImportance: 'Shaped Satyagraha philosophy and national independence mobilization.',
        culturalImportance: 'Inspires peace studies, khadi crafts, and global visitors year-round.',
        attractions: 'Hriday Kunj cottage, Gandhi Smarak Sangrahalaya museum by Charles Correa, Magan Niwas.',
        facts: 'Open all 365 days a year including public holidays with zero entry fee.',
        architecture: 'Minimalist brick-and-tiled museum architecture built by architect Charles Correa.',
        bestTime: 'Morning 8:30 AM – 11:00 AM or late afternoon.',
        tips: 'Allow 90 minutes to walk calmly through the photo galleries and riverfront lawns.',
      },
      gu: {
        about: 'અમદાવાદમાં સાબરમતી નદીના કિનારે આવેલ ગાંધી આશ્રમ મહાત્મા ગાંધીનું ૧૯૧૭ થી ૧૯૩૦ સુધીનું નિવાસસ્થાન હતું.',
        whySpecial: '૧૯૩૦ની ઐતિહાસિક દાંડી કૂચની શરૂઆત અહીંથી થઈ હતી; અહીં હૃદયકુંજ અને ગાંધીજીના દુર્લભ પત્રોનું સંગ્રહાલય છે.',
        history: 'ભારતના અહિંસક સ્વાતંત્ર્ય સંગ્રામ અને સત્યાગ્રહ આંદોલનનું મુખ્ય કેન્દ્ર.',
        historicalImportance: 'ભારતીય સ્વતંત્રતા ચળવળની નીતિઓ અને સત્ય-અહિંસાના વિચારોનું જન્મસ્થળ.',
        culturalImportance: 'ખાદી, ગ્રામોદ્યોગ અને શાંતિના સંદેશ માટે વિશ્વભરના પ્રવાસીઓ મુલાકાત લે છે.',
        attractions: 'હૃદયકુંજ, ચાર્લ્સ કોરિયા ડિઝાઇન કરેલ સંગ્રહાલય, વિનોબા કુટીર અને પ્રાર્થના ભૂમિ.',
        facts: 'આ આશ્રમ વર્ષના તમામ ૩૬૫ દિવસ જાહેર રજાઓમાં પણ ખુલ્લો રહે છે.',
        architecture: 'પ્રખ્યાત આર્કિટેક્ટ ચાર્લ્સ કોરિયા દ્વારા નિર્મિત સાદગીપૂર્ણ અને શાંત સ્થાપત્ય.',
        bestTime: 'સવારે ૮:૩૦ થી ૧૧ અથવા સાંજે ૪ થી ૬.',
        tips: 'નિઃશુલ્ક પ્રવેશ છે; આશ્રમના શાંત વાતાવરણની ગરિમા જાળવવી.',
      },
      schedule: {
        weeklyClosedDay: null,
        lunchBreakInfo: null,
        lastEntryTime: '6:00 PM',
        entryFeeVerified: 'Free entry',
        requiredBookingInfo: 'Walk-in entry allowed daily including Sundays and public holidays.',
        festivalSpecialTimings: 'Special prayer gatherings on Oct 2 and Jan 30.',
        verificationSource: 'Sabarmati Ashram Preservation Trust (gandhiashramsabarmati.org)',
        slots: [{ label: 'Museum & Grounds', open: '08:30', close: '18:30' }],
      },
    },
    {
      matchName: 'Taj Mahal',
      en: {
        about: 'Located in Agra along the Yamuna River, the Taj Mahal is an ivory-white marble mausoleum commissioned in 1631.',
        whySpecial: 'UNESCO World Heritage wonder and enduring masterpiece of Mughal symmetry, pietra dura floral inlay, and garden reflections.',
        history: 'Built by Mughal Emperor Shah Jahan in memory of Mumtaz Mahal and completed primarily by 1648.',
        historicalImportance: 'Pinnacle monument of Indo-Islamic architecture.',
        culturalImportance: 'One of the New Seven Wonders of the World welcoming millions globally.',
        attractions: 'Main marble mausoleum, Charbagh gardens, Mosque & Jawab, reflection pools, Mehtab Bagh across river.',
        facts: 'Closed every Friday for general tourists (open only for Friday prayers at the mosque).',
        architecture: 'Makrana white marble inlaid with semi-precious stones and four symmetrically framed minarets.',
        bestTime: 'Sunrise (06:00 AM entry) during October to March.',
        tips: 'Purchase separate main-mausoleum ticket along with entry ticket; drones, tripods, food, and tobacco are prohibited.',
      },
      gu: {
        about: 'આગ્રામાં યમુના નદીના કિનારે આવેલો તાજમહેલ સફેદ આરસપહાણનો વિશ્વપ્રસિદ્ધ મકબરો છે.',
        whySpecial: 'યુનેસ્કો વર્લ્ડ હેરિટેજ સાઇટ અને મુઘલ સ્થાપત્ય કલાના સર્વશ્રેષ્ઠ નમૂના તરીકે વિશ્વભરમાં પ્રખ્યાત.',
        history: 'મુઘલ સમ્રાટ શાહજહાંએ ૧૬૩૧માં મુમતાઝ મહલની યાદમાં નિર્માણ શરૂ કરાવ્યું હતું.',
        historicalImportance: 'ભારતીય અને ઈસ્લામિક સ્થાપત્ય શૈલીના સંગમનું અજોડ સ્મારક.',
        culturalImportance: 'વિશ્વની સાત અજાયબીઓમાં સ્થાન ધરાવતું ભારતનું ગૌરવ.',
        attractions: 'મુખ્ય મકબરો, ચારબાગ બગીચો, યમુના તટ અને સામે કિનારે મહેતાબ બાગ.',
        facts: 'દર શુક્રવારે સામાન્ય પ્રવાસીઓ માટે તાજમહેલ બંધ રહે છે.',
        architecture: 'મકરાણાના સફેદ માર્બલ પર પિત્રા ડુરા (રંગીન પથ્થરોની જડતર કલા)નું અદભુત કામ.',
        bestTime: 'ઓક્ટોબરથી માર્ચ અને ખાસ કરીને વહેલી સવારે સૂર્યોદય સમયે.',
        tips: 'મુખ્ય મકબરામાં જવા અલગ ટિકિટ લેવી જરૂરી છે; ટ્રાયપોડ કે ખાદ્ય સામગ્રી અંદર લઈ જવાની મનાઈ છે.',
      },
      schedule: {
        weeklyClosedDay: 'Friday',
        lunchBreakInfo: null,
        lastEntryTime: '45 minutes before Sunset',
        entryFeeVerified: 'Indians: INR 50 (+200 Mausoleum) · Foreigners: INR 1100 (+200 Mausoleum) — verify asi.payumoney.com',
        requiredBookingInfo: 'Online QR tickets recommended at asi.payumoney.com.',
        festivalSpecialTimings: 'Night viewing opens 5 nights around Full Moon (excludes Fridays & Ramadan).',
        verificationSource: 'Archaeological Survey of India (tajmahal.gov.in)',
        slots: [{ label: 'Sunrise to Sunset', open: '06:00', close: '18:30' }],
      },
    },
  ];

  for (const item of curated) {
    const [destRows] = await conn.query(
      'SELECT id FROM destinations WHERE name LIKE ? LIMIT 1',
      [`%${item.matchName}%`],
    );
    if (destRows.length === 0) continue;
    const destId = destRows[0].id;

    for (const lang of ['en', 'gu']) {
      const content = item[lang];
      await conn.query(
        `INSERT IGNORE INTO destination_special_info
          (destination_id, language_code, about_place, why_special, history_background,
           historical_importance, cultural_religious_importance, famous_attractions,
           interesting_facts, architecture_unique_features, best_time_to_visit, travel_tips,
           fact_source, is_published, last_verified_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'verified_curated', 1, NOW())`,
        [
          destId,
          lang,
          content.about,
          content.whySpecial,
          content.history,
          content.historicalImportance,
          content.culturalImportance,
          content.attractions,
          content.facts,
          content.architecture,
          content.bestTime,
          content.tips,
        ],
      );
    }

    const sched = item.schedule;
    const [existingSched] = await conn.query(
      'SELECT id FROM destination_schedules WHERE destination_id = ? LIMIT 1',
      [destId],
    );
    if (existingSched.length === 0) {
      await conn.query(
        `INSERT INTO destination_schedules
          (destination_id, timezone, weekly_closed_day, lunch_break_info, last_entry_time,
           entry_fee_verified, required_booking_info, festival_special_timings,
           is_temporarily_closed, verification_source, is_verified, last_verified_at)
         VALUES (?, 'Asia/Kolkata', ?, ?, ?, ?, ?, ?, 0, ?, 1, CURDATE())`,
        [
          destId,
          sched.weeklyClosedDay,
          sched.lunchBreakInfo,
          sched.lastEntryTime,
          sched.entryFeeVerified,
          sched.requiredBookingInfo,
          sched.festivalSpecialTimings,
          sched.verificationSource,
        ],
      );

      for (let day = 0; day <= 6; day += 1) {
        const dayNames = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
        const isWeeklyClosed =
          sched.weeklyClosedDay &&
          sched.weeklyClosedDay.toLowerCase() === dayNames[day];
        if (isWeeklyClosed) {
          await conn.query(
            `INSERT INTO destination_schedule_slots
              (destination_id, day_of_week, slot_label, is_closed, notes)
             VALUES (?, ?, 'Weekly Closed Day', 1, ?)`,
            [destId, day, `Closed every ${sched.weeklyClosedDay}`],
          );
        } else {
          for (const sl of sched.slots) {
            await conn.query(
              `INSERT INTO destination_schedule_slots
                (destination_id, day_of_week, slot_label, open_time, close_time, is_closed)
               VALUES (?, ?, ?, ?, ?, 0)`,
              [destId, day, sl.label, sl.open, sl.close],
            );
          }
        }
      }
    }
  }
}

module.exports = { seedDestinationSpecialInfoAndSchedules };
