import * as Calendar from 'expo-calendar';
import { Platform } from 'react-native';

export async function upcoming(requestAccess: boolean) {
  if (Platform.OS !== 'ios') {
    if (requestAccess) throw new Error('Calendar is available on iOS.');
    return null;
  }
  const permission = requestAccess
    ? await Calendar.requestCalendarPermissionsAsync()
    : await Calendar.getCalendarPermissionsAsync();
  if (!permission.granted) {
    if (requestAccess) throw new Error('Allow full calendar access in Settings to see commitments.');
    return null;
  }
  const calendars = await Calendar.getCalendarsAsync(Calendar.EntityTypes.EVENT);
  const now = new Date();
  const end = new Date(now);
  end.setDate(end.getDate() + 7);
  const events = calendars.length
    ? await Calendar.getEventsAsync(calendars.map(calendar => calendar.id), now, end)
    : [];
  return events.sort((a, b) => new Date(a.startDate).getTime() - new Date(b.startDate).getTime()).slice(0, 20);
}

export async function destination() {
  const permission = await Calendar.getCalendarPermissionsAsync();
  if (!permission.granted) throw new Error('Load upcoming commitments first to grant calendar access.');
  const calendar = await Calendar.getDefaultCalendarAsync();
  if (!calendar?.allowsModifications) throw new Error('Set a writable default calendar in iOS Settings.');
  return calendar;
}

export function confirmEvent(calendarId: string, title: string, start: string, end: string) {
  return Calendar.createEventAsync(calendarId, {
    title,
    startDate: new Date(start),
    endDate: new Date(end),
  });
}

export type { Event, Calendar as DeviceCalendar } from 'expo-calendar';

