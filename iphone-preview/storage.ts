import { empty, parseBackup, clone } from "../mobile/src/data";
const key = "timepocket.iphone.v1";
export function openDatabaseSync() {
  const storage = window.localStorage;
  let last = storage.getItem(key);
  let current = last === null ? empty() : parseBackup(last);
  const save = (next) => {
    if (storage.getItem(key) !== last)
      throw Error("다른 탭에서 기록이 바뀌었어요. 새로고침해 주세요.");
    const text = JSON.stringify(next),
      checked = parseBackup(text);
    try {
      storage.setItem(key, text);
    } catch {
      throw Error("Safari 저장 공간을 확인해 주세요. 이전 기록을 유지했어요.");
    }
    last = text;
    current = checked;
    return current;
  };
  return {
    get: () => current,
    change(fn) {
      const next = clone(current);
      fn(next);
      return save(next);
    },
    restore: (raw) => save(parseBackup(raw)),
    clear() {
      const next = save(empty());
      storage.removeItem(key);
      last = null;
      return next;
    },
  };
}
export function repository(store) {
  return store;
}
export async function reconcile() {}
