import React, { useEffect, useState } from 'react';
import { apiFetch } from '../services/api';

const WEEKDAYS = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

const EMPTY_INFO = {
  aboutPlace: '',
  whySpecial: '',
  historyBackground: '',
  historicalImportance: '',
  culturalReligiousImportance: '',
  famousAttractions: '',
  interestingFacts: '',
  architectureUniqueFeatures: '',
  bestTimeToVisit: '',
  travelTips: '',
  factSource: 'verified_curated',
  isPublished: true,
};

export default function DestinationInfoScheduleModal({
  destination,
  onClose,
  onToast,
}: {
  destination: { id: number; name: string };
  onClose: () => void;
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [tab, setTab] = useState<'en' | 'gu' | 'schedule'>('en');
  const [infoEn, setInfoEn] = useState<any>({ ...EMPTY_INFO });
  const [infoGu, setInfoGu] = useState<any>({ ...EMPTY_INFO });
  const [schedule, setSchedule] = useState<any>({
    timezone: 'Asia/Kolkata',
    weeklyClosedDay: '',
    lunchBreakInfo: '',
    lastEntryTime: '',
    entryFeeVerified: '',
    requiredBookingInfo: '',
    festivalSpecialTimings: '',
    isTemporarilyClosed: false,
    temporaryClosureReason: '',
    verificationSource: '',
    isVerified: false,
    lastVerifiedAt: '',
    slots: [],
  });
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    Promise.all([
      apiFetch<any>(`/admin/destinations/${destination.id}/special-info`),
      apiFetch<any>(`/admin/destinations/${destination.id}/schedule`),
    ])
      .then(([infoData, schedData]) => {
        if (infoData?.en) setInfoEn({ ...EMPTY_INFO, ...infoData.en });
        if (infoData?.gu) setInfoGu({ ...EMPTY_INFO, ...infoData.gu });
        if (schedData) {
          setSchedule({
            timezone: schedData.timezone || 'Asia/Kolkata',
            weeklyClosedDay: schedData.weeklyClosedDay || '',
            lunchBreakInfo: schedData.lunchBreakInfo || '',
            lastEntryTime: schedData.lastEntryTime || '',
            entryFeeVerified: schedData.entryFeeVerified || '',
            requiredBookingInfo: schedData.requiredBookingInfo || '',
            festivalSpecialTimings: schedData.festivalSpecialTimings || '',
            isTemporarilyClosed: Boolean(schedData.isTemporarilyClosed),
            temporaryClosureReason: schedData.temporaryClosureReason || '',
            verificationSource: schedData.verificationSource || '',
            isVerified: Boolean(schedData.isVerified),
            lastVerifiedAt: schedData.lastVerifiedAt
              ? String(schedData.lastVerifiedAt).slice(0, 10)
              : '',
            slots: Array.isArray(schedData.slots) ? schedData.slots : [],
          });
        }
      })
      .catch((err) => onToast('error', err.message));
  }, [destination.id]);

  async function saveInfo(lang: 'en' | 'gu') {
    setSaving(true);
    try {
      const body = lang === 'en' ? infoEn : infoGu;
      await apiFetch(`/admin/destinations/${destination.id}/special-info`, {
        method: 'PUT',
        body: { ...body, languageCode: lang },
      });
      onToast(
        'success',
        `Saved ${lang === 'en' ? 'English' : 'Gujarati'} destination information`,
      );
    } catch (err: any) {
      onToast('error', err.message);
    } finally {
      setSaving(false);
    }
  }

  async function saveSchedule(e: React.FormEvent) {
    e.preventDefault();
    setSaving(true);
    try {
      await apiFetch(`/admin/destinations/${destination.id}/schedule`, {
        method: 'PUT',
        body: schedule,
      });
      onToast('success', 'Verified visiting schedule & slots updated');
    } catch (err: any) {
      onToast('error', err.message);
    } finally {
      setSaving(false);
    }
  }

  const activeInfo = tab === 'gu' ? infoGu : infoEn;
  const setActiveInfo = tab === 'gu' ? setInfoGu : setInfoEn;

  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4 overflow-y-auto">
      <div className="card w-full max-w-4xl max-h-[92vh] overflow-y-auto !mb-0 shadow-2xl">
        <div className="flex items-center justify-between gap-3 mb-4 border-b border-slate-200 dark:border-slate-700 pb-3">
          <div>
            <h2 className="text-lg font-extrabold">
              {destination.name} — Special Info & Visiting Timings
            </h2>
            <p className="text-xs text-slate-500">
              Manage verified English/Gujarati history, attractions, and multi-slot daily schedules
            </p>
          </div>
          <button className="btn btn-outline" onClick={onClose}>
            Close
          </button>
        </div>

        <div className="flex flex-wrap gap-2 mb-4">
          <button
            className={`btn ${tab === 'en' ? 'btn-primary' : 'btn-outline'}`}
            onClick={() => setTab('en')}
          >
            English Info (EN)
          </button>
          <button
            className={`btn ${tab === 'gu' ? 'btn-primary' : 'btn-outline'}`}
            onClick={() => setTab('gu')}
          >
            Gujarati Info (ગુજરાતી)
          </button>
          <button
            className={`btn ${tab === 'schedule' ? 'btn-primary' : 'btn-outline'}`}
            onClick={() => setTab('schedule')}
          >
            Opening Hours & Schedule
          </button>
        </div>

        {tab !== 'schedule' ? (
          <div className="space-y-3">
            <div className="grid">
              <div>
                <label>Content Verification Source</label>
                <select
                  value={activeInfo.factSource}
                  onChange={(e) =>
                    setActiveInfo({ ...activeInfo, factSource: e.target.value })
                  }
                >
                  <option value="verified_curated">Verified Curated Facts</option>
                  <option value="ai_suggested">AI Assisted Suggestion</option>
                </select>
              </div>
              <div className="flex items-end pb-2">
                <label className="flex items-center gap-2 !mb-0 cursor-pointer">
                  <input
                    type="checkbox"
                    style={{ width: 16 }}
                    checked={Boolean(activeInfo.isPublished)}
                    onChange={(e) =>
                      setActiveInfo({ ...activeInfo, isPublished: e.target.checked })
                    }
                  />
                  Published on Mobile App
                </label>
              </div>
            </div>

            {[
              ['aboutPlace', '1. About This Place'],
              ['whySpecial', '2. Why Is This Place Special?'],
              ['historyBackground', '3. History & Background'],
              ['historicalImportance', '4. Historical Importance'],
              ['culturalReligiousImportance', '5. Cultural & Religious Importance'],
              ['famousAttractions', '6. Famous Attractions'],
              ['interestingFacts', '7. Interesting Facts'],
              ['architectureUniqueFeatures', '8. Architecture, Nature or Unique Features'],
              ['bestTimeToVisit', '9. Best Time to Visit'],
              ['travelTips', '10. Travel Tips'],
            ].map(([key, label]) => (
              <div key={key}>
                <label>{label}</label>
                <textarea
                  rows={2}
                  value={activeInfo[key] || ''}
                  onChange={(e) =>
                    setActiveInfo({ ...activeInfo, [key]: e.target.value })
                  }
                />
              </div>
            ))}

            <div className="flex justify-end pt-2">
              <button
                className="btn btn-primary"
                disabled={saving}
                onClick={() => saveInfo(tab)}
              >
                {saving
                  ? 'Saving...'
                  : `Save ${tab === 'en' ? 'English' : 'Gujarati'} Content`}
              </button>
            </div>
          </div>
        ) : (
          <form onSubmit={saveSchedule} className="space-y-4">
            <div className="grid">
              <div>
                <label>Timezone (Local IANA)</label>
                <input
                  value={schedule.timezone}
                  onChange={(e) =>
                    setSchedule({ ...schedule, timezone: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Weekly Closed Day (e.g. Monday, Friday, or empty)</label>
                <input
                  value={schedule.weeklyClosedDay}
                  onChange={(e) =>
                    setSchedule({ ...schedule, weeklyClosedDay: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Lunch Break / Midday Closure</label>
                <input
                  placeholder="e.g. 1:00 PM - 5:00 PM"
                  value={schedule.lunchBreakInfo}
                  onChange={(e) =>
                    setSchedule({ ...schedule, lunchBreakInfo: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Last Entry Time</label>
                <input
                  placeholder="e.g. 5:00 PM"
                  value={schedule.lastEntryTime}
                  onChange={(e) =>
                    setSchedule({ ...schedule, lastEntryTime: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Verified Entry Fee</label>
                <input
                  placeholder="Only verified fee info"
                  value={schedule.entryFeeVerified}
                  onChange={(e) =>
                    setSchedule({ ...schedule, entryFeeVerified: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Required Booking Info</label>
                <input
                  value={schedule.requiredBookingInfo}
                  onChange={(e) =>
                    setSchedule({ ...schedule, requiredBookingInfo: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Festival / Special Holiday Timings</label>
                <input
                  value={schedule.festivalSpecialTimings}
                  onChange={(e) =>
                    setSchedule({
                      ...schedule,
                      festivalSpecialTimings: e.target.value,
                    })
                  }
                />
              </div>
              <div>
                <label>Official Verification Source</label>
                <input
                  placeholder="Official Trust / ASI / Gov URL"
                  value={schedule.verificationSource}
                  onChange={(e) =>
                    setSchedule({ ...schedule, verificationSource: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Last Verified Date</label>
                <input
                  type="date"
                  value={schedule.lastVerifiedAt}
                  onChange={(e) =>
                    setSchedule({ ...schedule, lastVerifiedAt: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Temporary Closure Reason (if closed)</label>
                <input
                  value={schedule.temporaryClosureReason}
                  onChange={(e) =>
                    setSchedule({
                      ...schedule,
                      temporaryClosureReason: e.target.value,
                    })
                  }
                />
              </div>
            </div>

            <div className="flex flex-wrap gap-6">
              <label className="flex items-center gap-2 !mb-0 cursor-pointer">
                <input
                  type="checkbox"
                  style={{ width: 16 }}
                  checked={Boolean(schedule.isVerified)}
                  onChange={(e) =>
                    setSchedule({ ...schedule, isVerified: e.target.checked })
                  }
                />
                Verified Official Visiting Hours
              </label>
              <label className="flex items-center gap-2 !mb-0 cursor-pointer">
                <input
                  type="checkbox"
                  style={{ width: 16 }}
                  checked={Boolean(schedule.isTemporarilyClosed)}
                  onChange={(e) =>
                    setSchedule({
                      ...schedule,
                      isTemporarilyClosed: e.target.checked,
                    })
                  }
                />
                Temporarily Closed Now
              </label>
            </div>

            <div className="border-t border-slate-200 dark:border-slate-700 pt-3">
              <div className="flex items-center justify-between mb-2">
                <h4 className="text-sm font-bold">
                  Day-of-Week & Special Holiday Slots ({schedule.slots.length})
                </h4>
                <button
                  type="button"
                  className="btn btn-outline"
                  onClick={() =>
                    setSchedule({
                      ...schedule,
                      slots: [
                        ...schedule.slots,
                        {
                          dayOfWeek: 0,
                          specialDate: '',
                          slotLabel: 'Visiting Hours',
                          openTime: '08:00',
                          closeTime: '18:00',
                          isClosed: false,
                        },
                      ],
                    })
                  }
                >
                  + Add Time Slot
                </button>
              </div>
              {schedule.slots.map((slot: any, idx: number) => (
                <div
                  key={idx}
                  className="grid grid-cols-2 md:grid-cols-6 gap-2 items-end mb-2 p-2 rounded-lg bg-slate-50 dark:bg-slate-900"
                >
                  <div>
                    <label>Weekday</label>
                    <select
                      value={slot.dayOfWeek ?? ''}
                      onChange={(e) => {
                        const copy = [...schedule.slots];
                        copy[idx] = {
                          ...slot,
                          dayOfWeek:
                            e.target.value === '' ? null : Number(e.target.value),
                        };
                        setSchedule({ ...schedule, slots: copy });
                      }}
                    >
                      <option value="">Special Date</option>
                      {WEEKDAYS.map((w, wi) => (
                        <option key={w} value={wi}>
                          {w}
                        </option>
                      ))}
                    </select>
                  </div>
                  <div>
                    <label>Special Date</label>
                    <input
                      type="date"
                      value={slot.specialDate || ''}
                      onChange={(e) => {
                        const copy = [...schedule.slots];
                        copy[idx] = { ...slot, specialDate: e.target.value };
                        setSchedule({ ...schedule, slots: copy });
                      }}
                    />
                  </div>
                  <div>
                    <label>Label</label>
                    <input
                      value={slot.slotLabel || ''}
                      onChange={(e) => {
                        const copy = [...schedule.slots];
                        copy[idx] = { ...slot, slotLabel: e.target.value };
                        setSchedule({ ...schedule, slots: copy });
                      }}
                    />
                  </div>
                  <div>
                    <label>Open</label>
                    <input
                      type="time"
                      disabled={Boolean(slot.isClosed)}
                      value={slot.openTime || ''}
                      onChange={(e) => {
                        const copy = [...schedule.slots];
                        copy[idx] = { ...slot, openTime: e.target.value };
                        setSchedule({ ...schedule, slots: copy });
                      }}
                    />
                  </div>
                  <div>
                    <label>Close</label>
                    <input
                      type="time"
                      disabled={Boolean(slot.isClosed)}
                      value={slot.closeTime || ''}
                      onChange={(e) => {
                        const copy = [...schedule.slots];
                        copy[idx] = { ...slot, closeTime: e.target.value };
                        setSchedule({ ...schedule, slots: copy });
                      }}
                    />
                  </div>
                  <div className="flex gap-1.5">
                    <button
                      type="button"
                      className="btn btn-outline !px-2"
                      onClick={() => {
                        const copy = [...schedule.slots];
                        copy[idx] = { ...slot, isClosed: !slot.isClosed };
                        setSchedule({ ...schedule, slots: copy });
                      }}
                    >
                      {slot.isClosed ? 'Closed' : 'Open'}
                    </button>
                    <button
                      type="button"
                      className="btn btn-danger !px-2"
                      onClick={() => {
                        const copy = schedule.slots.filter(
                          (_: any, i: number) => i !== idx,
                        );
                        setSchedule({ ...schedule, slots: copy });
                      }}
                    >
                      ✕
                    </button>
                  </div>
                </div>
              ))}
            </div>

            <div className="flex justify-end">
              <button type="submit" className="btn btn-primary" disabled={saving}>
                {saving ? 'Saving...' : 'Save Visiting Schedule'}
              </button>
            </div>
          </form>
        )}
      </div>
    </div>
  );
}
