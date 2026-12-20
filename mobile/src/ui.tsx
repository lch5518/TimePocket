import { useState, type ReactNode } from "react";
import {
  View,
  Text,
  Pressable,
  TextInput,
  StyleSheet,
  ScrollView,
  KeyboardAvoidingView,
  Platform,
  Switch,
  Alert,
  Modal,
  type TextInputProps,
} from "react-native";
import Constants from "expo-constants";
import DateTimePicker from "@react-native-community/datetimepicker";
import Svg, { Path } from "react-native-svg";
import {
  clock,
  dayLabel,
  pad,
  duration,
  durationInput,
  inputMinutes,
  durationParts,
  type DurationInput,
} from "./clock";
import type { State } from "./data";
import type { Plan } from "./plan";
export const bg = "#17171F",
  ink = "#FFFAF4",
  dim = "#C3C2CE",
  muted = "#A3A2B3",
  sun = "#FFB559",
  mint = "#87EBD0",
  panel = "#23232F",
  raised = "#30303E",
  stroke = "#494958",
  selectedSurface = "#514134",
  touchSize = Platform.OS === "ios" ? 46 : 48;
export const radius = { small: 9, control: 12, card: 16, sheet: 21 } as const;
export type Page = {
  kind: string;
  id?: string;
  day?: string;
  index?: number;
  idea?: string;
  period?: import("./usage").Period;
  onCreated?: (id: string) => void;
};
export type UI = {
  s: State;
  t: number;
  p: Plan;
  page: Page;
  go: (kind: string, props?: Omit<Page, "kind">) => void;
  home: () => void;
  back: () => void;
  save: (fn: (s: State) => void, after?: () => void) => boolean;
  restore: (raw?: string) => void;
  refresh: () => void;
  status: string;
};
const paths = {
  trash:
    "M3 6h18M9 6V3h6v3M5 6l1 14a1 1 0 0 0 1 1h10a1 1 0 0 0 1-1l1-14M10 10v7M14 10v7",
  folder:
    "M2 6a2 2 0 0 1 2-2h5l3 3h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z",
  up: "M6 15l6-6 6 6",
  down: "M6 9l6 6 6-6",
  order: "M7 19V5m-4 4 4-4 4 4m6-4v14m-4-4 4 4 4-4",
  pause: "M8 5v14M16 5v14",
  chart: "M4 19v-7M12 19V5M20 19V9",
  list: "M9 6h12M9 12h12M9 18h12M3 6h1M3 12h1M3 18h1",
  back: "M14 5l-7 7 7 7",
  next: "M9 5l7 7-7 7",
  plus: "M12 5v14M5 12h14",
  close: "M6 6l12 12M6 18L18 6",
  today:
    "M7 3v4m10-4v4M3 10h18M6 5h12q3 0 3 3v10q0 3-3 3H6q-3 0-3-3V8q0-3 3-3M8 14h2m4 0h2m-8 3h2",
  week: "M4 20V10h3v10zM11 20V4h3v16zM18 20V8h3v12z",
  history: "M3 12a9 9 0 1 0 2-6L3 8m0-5v5h5m4-1v5l3 2",
  settings:
    "M4 7h4m5 0h7M4 17h8m5 0h3M8 7a2.5 2.5 0 1 1 5 0 2.5 2.5 0 0 1-5 0M12 17a2.5 2.5 0 1 1 5 0 2.5 2.5 0 0 1-5 0",
  star: "M12 3q1 8 9 9-8 1-9 9-1-8-9-9 8-1 9-9Z",
  time: "M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 7v5l3 2",
  check: "M5 12l4 4L19 6",
  moon: "M20.5 14.4A9 9 0 0 1 9.6 3.5 9 9 0 1 0 20.5 14.4Z",
  edit: "M5 15l12-12 4 4-12 12-5 1zM14 6l4 4",
  job: "M20 12v6a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h8M9 11l3 3 9-10",
  arrow: "M4 12h16m-7-7 7 7-7 7",
};
type IconName = keyof typeof paths;
export function Icon({
  name,
  color = ink,
  size = 22,
}: {
  name: IconName;
  color?: string;
  size?: number;
}) {
  return (
    <Svg
      accessible={false}
      aria-hidden={true}
      width={size}
      height={size}
      viewBox="0 0 24 24"
    >
      <Path
        d={paths[name]}
        fill="none"
        stroke={color}
        strokeWidth={name === "pause" || name === "chart" ? 2.8 : 1.9}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}
export const st = StyleSheet.create({
  fill: { flex: 1 },
  row: { flexDirection: "row", alignItems: "center", gap: 10 },
  wrap: {
    flexDirection: "row",
    flexWrap: "wrap",
    gap: 8,
    alignItems: "center",
  },
  content: {
    paddingHorizontal: 22,
    paddingBottom: 42,
    paddingTop: 10,
    gap: 13,
    width: "100%",
    maxWidth: 620,
    alignSelf: "center",
  },
  bar: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    paddingVertical: 7,
    paddingHorizontal: 15,
    gap: 6,
    alignSelf: "center",
    width: "100%",
    maxWidth: 650,
  },
  heading: {
    color: ink,
    fontWeight: "800",
    fontSize: 21,
    letterSpacing: -0.6,
    textAlign: "center",
    flex: 1,
  },
  label: { color: ink, fontWeight: "600", fontSize: 17, letterSpacing: -0.35 },
  hint: { color: dim, fontSize: 14, lineHeight: 22, letterSpacing: -0.15 },
  big: { color: ink, fontSize: 29, letterSpacing: -1, fontWeight: "800" },
  section: {
    fontWeight: "700",
    fontSize: 15,
    color: dim,
    marginTop: 14,
    marginBottom: 1,
  },
  card: {
    backgroundColor: panel,
    borderRadius: radius.card,
    padding: 18,
    gap: 12,
  },
  line: { height: StyleSheet.hairlineWidth, backgroundColor: "#41414D" },
  btn: {
    flexDirection: "row",
    gap: 8,
    minHeight: 54,
    paddingHorizontal: 16,
    paddingVertical: 13,
    alignItems: "center",
    justifyContent: "center",
    backgroundColor: raised,
    borderRadius: radius.control,
  },
  round: {
    minWidth: touchSize,
    minHeight: touchSize,
    alignItems: "center",
    justifyContent: "center",
    borderRadius: radius.control,
  },
  input: {
    fontSize: 17,
    color: ink,
    backgroundColor: "#2B2B39",
    borderRadius: radius.control,
    minHeight: 51,
    paddingHorizontal: 15,
    paddingVertical: 13,
  },
  field: {
    minWidth: 0,
    maxWidth: "100%",
    alignSelf: "stretch",
    borderWidth: 2,
    borderColor: "transparent",
    paddingHorizontal: 13,
    paddingVertical: 11,
  },
  chip: {
    minHeight: touchSize,
    borderWidth: 1,
    borderColor: "transparent",
    maxWidth: "100%",
    borderRadius: radius.small,
    paddingHorizontal: 14,
    justifyContent: "center",
    backgroundColor: raised,
    alignItems: "center",
  },
  rowbtn: {
    flexDirection: "row",
    alignItems: "center",
    gap: 13,
    minHeight: 55,
    paddingVertical: 6,
  },
  emblem: {
    height: 42,
    width: 42,
    borderRadius: radius.small,
    alignItems: "center",
    justifyContent: "center",
  },
  number: {
    color: ink,
    fontSize: 32,
    fontWeight: "800",
    letterSpacing: -1.1,
    fontVariant: ["tabular-nums"],
  },
});
export function Header({
  u,
  title,
  children,
  scroll = true,
}: {
  scroll?: boolean;
  u: UI;
  title: string;
  children: ReactNode;
}) {
  return (
    <KeyboardAvoidingView
      style={st.fill}
      behavior={Platform.OS === "ios" ? "padding" : undefined}
    >
      <View
        style={[
          st.bar,
          Platform.OS === "ios" &&
            Constants.executionEnvironment === "storeClient" && {
              paddingRight: 60,
            },
        ]}
      >
        <Round icon="back" label="뒤로" tap={u.back} />
        <Text style={st.heading} accessibilityRole="header">
          {title}
        </Text>
        <Round icon="close" label="홈으로" tap={u.home} />
      </View>
      {scroll ? (
        <ScrollView
          contentContainerStyle={st.content}
          keyboardShouldPersistTaps="handled"
          keyboardDismissMode="on-drag"
          showsVerticalScrollIndicator={false}
        >
          {children}
        </ScrollView>
      ) : (
        children
      )}
    </KeyboardAvoidingView>
  );
}
export function Round({
  icon,
  label,
  tap,
  color = ink,
  id,
}: {
  icon: IconName;
  label: string;
  tap: () => void;
  color?: string;
  id?: string;
}) {
  return (
    <Pressable
      testID={id}
      accessibilityRole="button"
      accessibilityLabel={label}
      onPress={tap}
      style={({ pressed }) => [
        st.round,
        pressed && { backgroundColor: "#32323F" },
      ]}
    >
      <Icon name={icon} color={color} />
    </Pressable>
  );
}
export function Btn({
  label,
  tap,
  color,
  id,
  sub,
  icon,
  disabled,
}: {
  label: string;
  tap: () => void;
  color?: string;
  id?: string;
  sub?: string;
  icon?: IconName;
  disabled?: boolean;
}) {
  return (
    <Pressable
      testID={id}
      accessibilityRole="button"
      accessibilityLabel={label}
      disabled={disabled}
      accessibilityState={{ disabled: !!disabled }}
      onPress={tap}
      style={({ pressed }) => [
        st.btn,
        color && { backgroundColor: color, minHeight: 59 },
        (pressed || disabled) && { opacity: 0.58 },
      ]}
    >
      {icon && <Icon name={icon} color={color ? bg : (sub ?? ink)} size={18} />}
      <Text
        style={[
          st.label,
          {
            flexShrink: 1,
            fontSize: color ? 19 : 16,
            fontWeight: "700",
            textAlign: "center",
            color: color ? bg : (sub ?? ink),
          },
        ]}
      >
        {label}
      </Text>
    </Pressable>
  );
}
export function Chip({
  label,
  tap,
  selected = false,
}: {
  label: string;
  tap: () => void;
  selected?: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ selected }}
      onPress={tap}
      style={({ pressed }) => [
        st.chip,
        selected && {
          backgroundColor: sun + "24",
          borderColor: sun + "70",
          borderWidth: 1,
        },
        pressed && { opacity: 0.65 },
      ]}
    >
      <Text style={[st.label, { fontSize: 15, color: selected ? sun : dim }]}>
        {label}
      </Text>
    </Pressable>
  );
}
export const Card = ({ children }: { children: ReactNode }) => (
  <View style={st.card}>{children}</View>
);
export const Line = () => <View style={st.line} />;
export const Label = ({ children }: { children: ReactNode }) => (
  <Text style={st.label}>{children}</Text>
);
export const Hint = ({
  children,
  color = dim,
}: {
  children: ReactNode;
  color?: string;
}) => (
  <Text style={[st.hint, { color }]} lineBreakStrategyIOS="hangul-word">
    {children}
  </Text>
);
export const Section = ({ children }: { children: ReactNode }) => (
  <Text style={st.section} accessibilityRole="header">
    {children}
  </Text>
);
export function Row({
  title,
  note,
  tap,
  icon,
  color = sun,
  value,
  id,
}: {
  title: string;
  note?: string;
  tap: () => void;
  icon?: IconName;
  color?: string;
  value?: string;
  id?: string;
}) {
  return (
    <Pressable
      testID={id}
      accessibilityRole="button"
      onPress={tap}
      style={({ pressed }) => [st.rowbtn, pressed && { opacity: 0.6 }]}
    >
      {icon && (
        <View style={[st.emblem, { backgroundColor: color + "18" }]}>
          <Icon name={icon} color={color} />
        </View>
      )}
      <View style={{ flex: 1, gap: 4 }}>
        <Label>{title}</Label>
        {!!note && <Hint>{note}</Hint>}
      </View>
      {value && (
        <Text style={[st.label, { fontSize: 15, color }]}>{value}</Text>
      )}
      <Icon name="next" color={muted} size={17} />
    </Pressable>
  );
}
export function Field({
  label,
  unit,
  style,
  onFocus,
  onBlur,
  ...props
}: TextInputProps & { label: string; unit?: string }) {
  const [focused, setFocused] = useState(false);
  return (
    <View
      style={[
        { gap: 8, minWidth: 0, maxWidth: "100%" },
        unit && st.row,
        unit && st.fill,
      ]}
    >
      {!unit && <Text style={[st.hint, { fontWeight: "600" }]}>{label}</Text>}
      <TextInput
        accessibilityLabel={label}
        maxLength={80}
        placeholderTextColor={muted}
        selectionColor={sun}
        underlineColorAndroid="transparent"
        {...props}
        onFocus={(e) => {
          setFocused(true);
          onFocus?.(e);
        }}
        onBlur={(e) => {
          setFocused(false);
          onBlur?.(e);
        }}
        style={[
          st.input,
          st.field,
          unit && {
            flex: 1,
            paddingHorizontal: 8,
            textAlign: "center",
            fontVariant: ["tabular-nums"],
          },
          props.multiline && { minHeight: 84, textAlignVertical: "top" },
          style,
          focused && { borderColor: sun },
        ]}
      />
      {unit && <Text style={st.label}>{unit}</Text>}
    </View>
  );
}
export function Toggle({
  label,
  value,
  set,
}: {
  label: string;
  value: boolean;
  set: (v: boolean) => void;
}) {
  return (
    <View style={[st.row, { minHeight: 46 }]}>
      <Text style={[st.label, st.fill]}>{label}</Text>
      <Switch
        accessibilityLabel={label}
        value={value}
        trackColor={{ true: sun, false: "#454556" }}
        thumbColor={ink}
        onValueChange={set}
      />
    </View>
  );
}
type Pick = { label: string } & (
  | { date: string; set: (s: string) => void }
  | { minute: number; set: (m: number) => void }
);
export function PickTime(x: Pick) {
  const [visible, show] = useState(false);
  const date = "date" in x;
  const value = date
    ? new Date(x.date + "T12:00:00")
    : new Date(2025, 0, 2, Math.floor(x.minute / 60), x.minute % 60);
  const label = date ? dayLabel(x.date) : clock(x.minute);
  const picker = visible ? (
    <DateTimePicker
      value={value}
      mode={date ? "date" : "time"}
      is24Hour
      themeVariant="dark"
      display={Platform.OS === "ios" ? "spinner" : "default"}
      onDismiss={() => show(false)}
      onValueChange={(_, d) => {
        if (Platform.OS !== "ios") show(false);
        if (date)
          x.set(
            d.getFullYear() +
              "-" +
              pad(d.getMonth() + 1) +
              "-" +
              pad(d.getDate()),
          );
        else x.set(d.getHours() * 60 + d.getMinutes());
      }}
    />
  ) : null;
  return (
    <View style={st.fill}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={x.label + " " + label}
        onPress={() => show(true)}
        style={[st.input, { gap: 5 }]}
      >
        <Hint>{x.label}</Hint>
        <Label>{label}</Label>
      </Pressable>
      {Platform.OS === "ios" ? (
        <Modal
          visible={visible}
          transparent
          animationType="fade"
          onRequestClose={() => show(false)}
        >
          <View
            style={{
              flex: 1,
              backgroundColor: "#0008",
              justifyContent: "flex-end",
            }}
          >
            <Pressable style={st.fill} onPress={() => show(false)} />
            <View style={[st.card, { paddingBottom: 42 }]}>
              <Label>{x.label}</Label>
              {picker}
              <Btn color={sun} label="확인" tap={() => show(false)} />
            </View>
          </View>
        </Modal>
      ) : (
        picker
      )}
    </View>
  );
}
export function DurationText({
  seconds,
  size,
  color = ink,
  id,
}: {
  seconds: number;
  size: number;
  color?: string;
  id?: string;
}) {
  return (
    <View
      accessible
      accessibilityLabel={duration(seconds)}
      testID={id}
      style={[st.wrap, { gap: size * 0.22, alignItems: "baseline" }]}
    >
      {durationParts(seconds).map(([value, unit]) => (
        <Text
          key={unit}
          maxFontSizeMultiplier={1.25}
          style={[st.number, { color, fontSize: size }]}
        >
          {value}
          <Text
            style={{
              fontSize: Math.round(size * 0.56),
              fontWeight: "700",
              letterSpacing: -0.4,
            }}
          >
            {unit}
          </Text>
        </Text>
      ))}
    </View>
  );
}
export function DurationField({
  v,
  set,
  label = "예상 소요 시간",
}: {
  v: DurationInput;
  set: (value: DurationInput) => void;
  label?: string;
}) {
  const total = inputMinutes(v);
  return (
    <View style={{ gap: 9 }}>
      <Text style={[st.hint, { fontWeight: "600" }]}>{label}</Text>
      <View style={st.wrap}>
        {(["hours", "minutes"] as const).map((key) => {
          const unit = key === "hours" ? "시간" : "분";
          return (
            <Field
              key={key}
              label={label + " (" + unit + ")"}
              unit={unit}
              value={v[key]}
              onChangeText={(text) => set({ ...v, [key]: text })}
              keyboardType="number-pad"
              placeholder="0"
              selectTextOnFocus
            />
          );
        })}
      </View>
      <View style={st.wrap}>
        {[15, 30, 60, 120].map((minutes) => (
          <Chip
            key={minutes}
            label={duration(minutes * 60)}
            selected={total === minutes}
            tap={() => set(durationInput(minutes))}
          />
        ))}
      </View>
      {Number(v.minutes) >= 60 && total <= 10080 && (
        <Hint>합계 {duration(total * 60)}</Hint>
      )}
    </View>
  );
}
export const report = (e: unknown) =>
  Alert.alert(
    "확인해 주세요",
    e instanceof Error ? e.message : "처리하지 못했어요. 다시 시도해 주세요.",
  );
export const confirm = (
  title: string,
  body: string,
  label: string,
  action: () => void,
  destructive = false,
) =>
  Alert.alert(title, body, [
    { text: "취소", style: "cancel" },
    {
      text: label,
      style: destructive ? "destructive" : "default",
      onPress: action,
    },
  ]);
