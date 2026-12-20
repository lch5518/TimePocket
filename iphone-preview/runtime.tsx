import { AccessibilityInfo as native, View } from "react-native-web";
export * from "react-native-web";
export const AccessibilityInfo = {
  ...native,
  sendAccessibilityEvent(element, event) {
    if (event === "focus") element?.focus?.({ preventScroll: true });
  },
};
export const BackHandler = {
  addEventListener() {
    return { remove() {} };
  },
};
export const Alert = {
  alert(title, description, buttons = []) {
    if (!buttons.length) {
      window.alert([title, description].filter(Boolean).join("\n\n"));
      return;
    }
    const dialog = document.createElement("dialog");
    const heading = document.createElement("h2");
    heading.textContent = title;
    dialog.append(heading);
    const message = document.createElement("p");
    message.textContent = description;
    dialog.append(message);
    for (const item of [...buttons].reverse()) {
      const btn = document.createElement("button");
      btn.textContent = item.text;
      btn.className = item.style || "positive";
      btn.onclick = () => {
        dialog.close();
        item.onPress?.();
      };
      dialog.append(btn);
    }
    dialog.onclose = () => dialog.remove();
    document.body.append(dialog);
    dialog.showModal();
  },
};
export const SafeAreaProvider = ({ children }) => <>{children}</>;
export const SafeAreaView = View;
export const useSafeAreaInsets = () => ({
  top: 0,
  bottom: 8,
  left: 0,
  right: 0,
});
export default { executionEnvironment: "browser" };
