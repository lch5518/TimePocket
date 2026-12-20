import * as N from "expo-notifications";
import { Platform } from "react-native";
import { reminders } from "./plan";
import { nowSec } from "./clock";
import type { State } from "./data";
const channel = "timepocket-reminders";
const prefix = "tp-mvp-";
N.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowBanner: false,
    shouldShowList: false,
    shouldPlaySound: false,
    shouldSetBadge: false,
  }),
});
export async function ask() {
  if (Platform.OS === "android")
    await N.setNotificationChannelAsync(channel, {
      name: "일정 전환",
      importance: N.AndroidImportance.HIGH,
    });
  let p = await N.getPermissionsAsync();
  if (!p.granted && p.canAskAgain) p = await N.requestPermissionsAsync();
  return p.granted;
}
export const exact = async () =>
  Platform.OS !== "android" ||
  (await N.getExactAlarmPermissionsAsync()).granted;
export const askExact = () => N.requestExactAlarmPermissionsAsync();
export const allowed = async () => (await N.getPermissionsAsync()).granted;
const own = (id: string) => id.startsWith(prefix);
let pending = Promise.resolve();
let revision = 0;
export function reconcile(s: State, erase = false) {
  const token = ++revision;
  const work = pending.then(async () => {
    if (token !== revision && !erase) return;
    const existing = (await N.getAllScheduledNotificationsAsync()).filter((x) =>
      own(x.identifier),
    );
    const enabled = s.prefs.alerts && (await allowed());
    const precise = enabled && (await exact());
    const targets = new Map(
      (enabled ? reminders(s, nowSec()) : []).map((e) => [prefix + e.id, e]),
    );
    for (const x of existing) {
      const target = targets.get(x.identifier);
      if (
        !erase &&
        target &&
        x.content.data?.at === target.time &&
        x.content.data?.precise === precise &&
        x.content.title === target.title
      )
        targets.delete(x.identifier);
      else await N.cancelScheduledNotificationAsync(x.identifier);
    }
    for (const n of await N.getPresentedNotificationsAsync()) {
      const id = n.request.identifier;
      if (
        own(id) &&
        (erase ||
          !s.prefs.alerts ||
          s.done[id.slice(prefix.length)] !== undefined ||
          s.ignored.includes(id.slice(prefix.length)))
      )
        await N.dismissNotificationAsync(id);
    }
    for (const [identifier, event] of targets) {
      if (token !== revision) return;
      if (event.time <= nowSec()) continue;
      await N.scheduleNotificationAsync({
        identifier,
        content: {
          title: event.title,
          body:
            event.type === "job"
              ? "시작할 시간이에요. 준비되면 할 일을 시작하세요."
              : event.type === "sleep"
                ? "오늘의 기록을 정리해 보세요."
                : "일정을 확인해 주세요.",
          sound: "default",
          data: { at: event.time, precise },
        },
        trigger: {
          type: N.SchedulableTriggerInputTypes.DATE,
          date: new Date(event.time * 1000),
          channelId: channel,
        },
      });
    }
  });
  pending = work.catch(() => {});
  return work;
}
