const test = require('node:test');
const assert = require('node:assert/strict');
const { pool } = require('../src/config/database');
const {
  fetchDynamicLocationImages,
  listDestinationPhotos,
} = require('../src/services/destinationImageService');

function buildMockWikiHttp(locationFixtures) {
  let callCount = 0;
  const calls = [];

  const httpGet = async (url, config = {}) => {
    callCount += 1;
    calls.push({ url, params: config.params });

    if (url.includes('w/api.php')) {
      const list = config.params?.list;
      if (list === 'search') {
        const q = String(config.params?.srsearch || '').toLowerCase();
        for (const [key, fixture] of Object.entries(locationFixtures)) {
          if (q.includes(key)) {
            return { data: { query: { search: [{ title: fixture.title }] } } };
          }
        }
        return { data: { query: { search: [] } } };
      }
      if (list === 'geosearch') {
        const coord = String(config.params?.gscoord || '');
        const [latStr = '', lngStr = ''] = coord.split('|');
        for (const fixture of Object.values(locationFixtures)) {
          if (
            fixture.coordLatPrefix &&
            latStr.startsWith(fixture.coordLatPrefix) &&
            lngStr.startsWith(fixture.coordLngPrefix)
          ) {
            return { data: { query: { geosearch: [{ title: fixture.title }] } } };
          }
        }
        return { data: { query: { geosearch: [] } } };
      }
    }

    if (url.includes('/page/summary/')) {
      const title = decodeURIComponent(url.split('/page/summary/')[1] || '');
      const fixture = Object.values(locationFixtures).find((f) => f.title === title);
      if (!fixture) return { data: {} };
      return {
        data: {
          title: fixture.title,
          originalimage: { source: fixture.fullUrl },
          thumbnail: { source: fixture.thumbUrl },
        },
      };
    }

    if (url.includes('/page/media-list/')) {
      const title = decodeURIComponent(url.split('/page/media-list/')[1] || '');
      const fixture = Object.values(locationFixtures).find((f) => f.title === title);
      if (!fixture) return { data: { items: [] } };
      return {
        data: {
          items: [
            {
              type: 'image',
              srcset: [
                { src: fixture.thumbUrl },
                { src: fixture.galleryFullUrl },
              ],
              caption: { text: `${fixture.title} Gallery View` },
              artist: { text: fixture.attribution || 'Wikimedia Photographer' },
            },
            // Unwanted SVG locator map must be filtered out
            {
              type: 'image',
              srcset: [{ src: '//upload.wikimedia.org/wikipedia/commons/locator_map.svg' }],
            },
          ],
        },
      };
    }

    return { data: {} };
  };

  return {
    httpGet,
    getCallCount: () => callCount,
    getCalls: () => calls,
  };
}

const FIXTURES = {
  'taj mahal': {
    title: 'Taj Mahal',
    fullUrl: 'https://upload.wikimedia.org/taj_mahal_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/taj_mahal_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/taj_mahal_2_full.jpg',
  },
  'dwarkadhish': {
    title: 'Dwarkadhish Temple',
    fullUrl: 'https://upload.wikimedia.org/dwarkadhish_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/dwarkadhish_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/dwarkadhish_2_full.jpg',
  },
  'somnath': {
    title: 'Somnath Temple',
    fullUrl: 'https://upload.wikimedia.org/somnath_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/somnath_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/somnath_2_full.jpg',
  },
  'statue of unity': {
    title: 'Statue of Unity',
    fullUrl: 'https://upload.wikimedia.org/statue_of_unity_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/statue_of_unity_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/statue_of_unity_2_full.jpg',
  },
  'gir': {
    title: 'Gir National Park',
    fullUrl: 'https://upload.wikimedia.org/gir_lions_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/gir_lions_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/gir_forest_2_full.jpg',
  },
  'manali': {
    title: 'Manali, Himachal Pradesh',
    fullUrl: 'https://upload.wikimedia.org/manali_snow_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/manali_snow_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/manali_valley_full.jpg',
  },
  'jaipur': {
    title: 'Hawa Mahal',
    fullUrl: 'https://upload.wikimedia.org/jaipur_hawa_mahal_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/jaipur_hawa_mahal_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/jaipur_amer_full.jpg',
  },
  geo_kutch: {
    title: 'Rann of Kutch',
    coordLatPrefix: '23.73',
    coordLngPrefix: '69.85',
    fullUrl: 'https://upload.wikimedia.org/rann_of_kutch_full.jpg',
    thumbUrl: 'https://upload.wikimedia.org/rann_of_kutch_400.jpg',
    galleryFullUrl: 'https://upload.wikimedia.org/rann_white_desert_full.jpg',
  },
};

test('resolves distinct location-specific images and excludes SVG maps', async () => {
  const mock = buildMockWikiHttp(FIXTURES);
  const queries = [
    { name: 'Taj Mahal', city: 'Agra', state: 'Uttar Pradesh' },
    { name: 'Dwarkadhish Temple', city: 'Dwarka', state: 'Gujarat' },
    { name: 'Somnath', city: 'Somnath', state: 'Gujarat' },
    { name: 'Statue of Unity', city: 'Kevadia', state: 'Gujarat' },
    { name: 'Gir National Park', city: 'Sasan Gir', state: 'Gujarat' },
    { name: 'Manali', city: 'Manali', state: 'Himachal Pradesh' },
    { name: 'Jaipur', city: 'Jaipur', state: 'Rajasthan' },
  ];

  const primaryUrls = new Set();
  for (const q of queries) {
    const res = await fetchDynamicLocationImages({
      ...q,
      limit: 5,
      httpGet: mock.httpGet,
    });
    assert.equal(res.source, 'wikimedia_dynamic');
    assert.ok(res.photos.length >= 2, `Expected gallery photos for ${q.name}`);
    assert.notEqual(res.photos[0].imageUrl, res.photos[0].thumbnailUrl);
    assert.ok(
      res.photos.every((p) => !p.imageUrl.endsWith('.svg')),
      'SVG maps must be filtered out',
    );
    assert.ok(
      !primaryUrls.has(res.photos[0].imageUrl),
      `Duplicate image URL returned for ${q.name}`,
    );
    primaryUrls.add(res.photos[0].imageUrl);
  }
  assert.equal(primaryUrls.size, queries.length);
});

test('falls back to coordinate GeoSearch when name search misses', async () => {
  const mock = buildMockWikiHttp(FIXTURES);
  const res = await fetchDynamicLocationImages({
    name: 'Unnamed Desert Salt Flat',
    city: 'Dhordo',
    state: 'Gujarat',
    lat: 23.7337,
    lng: 69.8597,
    httpGet: mock.httpGet,
  });

  assert.equal(res.source, 'wikimedia_dynamic');
  assert.equal(res.photos[0].imageUrl, FIXTURES.geo_kutch.fullUrl);
  assert.ok(
    mock.getCalls().some((c) => c.params?.list === 'geosearch'),
    'Should invoke Wikipedia GeoSearch with lat/lng',
  );
});

test('caches resolved images and deduplicates concurrent requests', async () => {
  const mock = buildMockWikiHttp(FIXTURES);
  const payload = {
    name: 'Unique Dedup Test Temple',
    city: 'Somnath',
    state: 'Gujarat',
    httpGet: mock.httpGet,
  };

  const [first, second, third] = await Promise.all([
    fetchDynamicLocationImages(payload),
    fetchDynamicLocationImages(payload),
    fetchDynamicLocationImages(payload),
  ]);

  assert.equal(first.photos[0].imageUrl, FIXTURES.somnath.fullUrl);
  assert.equal(second.photos[0].imageUrl, first.photos[0].imageUrl);
  assert.equal(third.photos[0].imageUrl, first.photos[0].imageUrl);

  const callsAfterConcurrent = mock.getCallCount();
  const fourth = await fetchDynamicLocationImages(payload);
  assert.equal(fourth.photos[0].imageUrl, first.photos[0].imageUrl);
  assert.equal(
    mock.getCallCount(),
    callsAfterConcurrent,
    'Cache hit should make 0 additional HTTP requests',
  );
});

test('returns empty photos rather than substituting Taj Mahal when no match exists', async () => {
  const mock = buildMockWikiHttp(FIXTURES);
  const res = await fetchDynamicLocationImages({
    name: 'Nonexistent Secret Hamlet 999',
    city: 'Nowhere',
    state: 'Unknown',
    httpGet: mock.httpGet,
  });

  assert.equal(res.source, 'none');
  assert.equal(res.photos.length, 0);
});

test('prefers curated MySQL destination_images before external providers', async () => {
  const originalQuery = pool.query;
  const mock = buildMockWikiHttp(FIXTURES);

  pool.query = async (sql, params) => {
    assert.match(sql, /FROM destination_images/);
    assert.deepEqual(params, [42]);
    return [
      [
        {
          id: 901,
          destination_id: 42,
          image_url: 'https://cdn.tripmitra.local/custom_dwarka.jpg',
          thumbnail_url: 'https://cdn.tripmitra.local/custom_dwarka_thumb.jpg',
          image_source: 'admin_upload',
          image_attribution: 'Admin Verified Photo',
          is_primary: 1,
          sort_order: 1,
          created_at: new Date().toISOString(),
        },
      ],
    ];
  };

  try {
    const dbOnly = await listDestinationPhotos(42);
    assert.equal(dbOnly.length, 1);
    assert.equal(dbOnly[0].imageSource, 'admin_upload');

    const res = await fetchDynamicLocationImages({
      destinationId: 42,
      name: 'Dwarkadhish Temple',
      city: 'Dwarka',
      httpGet: mock.httpGet,
    });
    assert.equal(res.source, 'mysql_destination_images');
    assert.equal(res.photos[0].imageUrl, 'https://cdn.tripmitra.local/custom_dwarka.jpg');
    assert.equal(mock.getCallCount(), 0);
  } finally {
    pool.query = originalQuery;
  }
});
