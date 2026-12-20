import { memo, useEffect, useRef } from "react";
import { Animated, Easing, View } from "react-native";
import Svg, {
  Circle,
  Defs,
  Ellipse,
  G,
  LinearGradient,
  Path,
  RadialGradient,
  Stop,
} from "react-native-svg";

type Props = { phase: string; reduce: boolean; star?: boolean; size: number };
export const Flame = memo(function Flame({
  phase,
  reduce,
  size,
  star = false,
}: Props) {
  const shine = star && phase !== "task";
  const closed = phase === "focus" || phase === "resumed";
  const paused = phase === "paused";
  const progress = useRef(new Animated.Value(1)).current;
  const previous = useRef(phase);
  useEffect(() => {
    const changed = previous.current !== phase;
    previous.current = phase;
    if (reduce || !changed) {
      progress.setValue(1);
      return;
    }
    progress.setValue(0);
    const animation = Animated.timing(progress, {
      toValue: 1,
      duration: phase === "reward" ? 660 : 390,
      easing: Easing.out(Easing.cubic),
      useNativeDriver: true,
    });
    animation.start();
    return () => animation.stop();
  }, [phase, reduce, progress]);
  const colors = shine
    ? ["#FFF7D6", "#FFD989", "#F79836"]
    : phase === "task"
      ? ["#FFF0BF", "#FFBA60", "#F48732"]
      : ["#FFE39F", "#FFAB47", "#F36B3C"];
  const ink = "#422521";
  const tip = "M0 -8 Q1 -1 7 0 Q1 1 0 8 Q-1 1 -7 0 Q-1 -1 0 -8Z";
  return (
    <View
      style={{ width: "100%", height: size, alignItems: "center" }}
      pointerEvents="none"
      aria-hidden={true}
      importantForAccessibility="no-hide-descendants"
    >
      <View style={{ position: "absolute", width: "100%", height: size }}>
        <Svg
          width="100%"
          height="100%"
          viewBox="0 0 420 300"
          preserveAspectRatio="none"
        >
          <Defs>
            <RadialGradient id="night" cx="50%" cy="52%" r="50%">
              <Stop offset="0" stopColor={colors[2]} stopOpacity={0.13} />
              <Stop offset={0.68} stopColor={colors[1]} stopOpacity={0.055} />
              <Stop offset="1" stopColor={colors[1]} stopOpacity="0" />
            </RadialGradient>
            <LinearGradient id="horizon" x1="0%" x2="100%" y1="0%" y2="0%">
              <Stop offset="0" stopColor={colors[0]} stopOpacity="0" />
              <Stop offset={0.5} stopColor={colors[0]} stopOpacity={0.24} />
              <Stop offset="1" stopColor={colors[0]} stopOpacity="0" />
            </LinearGradient>
          </Defs>
          <Ellipse cx="210" cy="150" rx="210" ry="148" fill="url(#night)" />
          <Ellipse
            cx="210"
            cy="257"
            rx="167"
            ry="18"
            fill="none"
            stroke="url(#horizon)"
            strokeWidth="1"
          />
          <Ellipse
            cx="210"
            cy="257"
            rx="117"
            ry="10"
            fill="url(#horizon)"
            opacity={0.23}
          />
          <G fill={colors[0]} opacity={0.65}>
            <Path d={tip} transform="translate(50 150) scale(.62)" />
            <Path d={tip} transform="translate(365 90) scale(.75)" />
            <Circle cx="33" cy="83" r="1.4" />
            <Circle cx="84" cy="59" r="1.7" />
            <Circle cx="69" cy="221" r="1.5" />
            <Circle cx="342" cy="173" r="1.8" />
            <Circle cx="380" cy="205" r="1.3" />
          </G>
        </Svg>
      </View>
      <Animated.View
        testID="flame"
        accessible={false}
        importantForAccessibility="no-hide-descendants"
        style={{
          transform: [
            {
              translateY: progress.interpolate({
                inputRange: [0, 0.4, 1],
                outputRange: [4, -8, 0],
              }),
            },
            {
              scale: progress.interpolate({
                inputRange: [0, 0.42, 1],
                outputRange: [0.9, 1.06, 1],
              }),
            },
          ],
        }}
      >
        <Svg width={size} height={size} viewBox="0 0 300 300">
          <Defs>
            <LinearGradient id="body" x1="30%" y1="0%" x2="65%" y2="100%">
              <Stop offset="0" stopColor={colors[0]} />
              <Stop offset={0.54} stopColor={colors[1]} />
              <Stop offset="1" stopColor={colors[2]} />
            </LinearGradient>
            <RadialGradient id="aura" cx="50%" cy="50%" r="50%">
              <Stop offset="0" stopColor={colors[2]} stopOpacity={0.24} />
              <Stop offset="1" stopColor={colors[2]} stopOpacity="0" />
            </RadialGradient>
          </Defs>
          <Circle cx="150" cy="151" r="147" fill="url(#aura)" />
          <Ellipse
            cx="150"
            cy="262"
            rx="58"
            ry="7"
            fill="#0E0D14"
            opacity={0.6}
          />
          <G fill={colors[0]}>
            <Path d={tip} transform="translate(52 99) scale(1.2)" />
            <Path d={tip} transform="translate(230 56) scale(.85)" />
            <Path d={tip} transform="translate(258 203) scale(.7)" />
            <Circle cx="89" cy="66" r="2" />
            <Circle cx="249" cy="117" r="2" />
            <Circle cx="46" cy="198" r="2" />
          </G>
          <Path
            d="M115 244 C97 240 92 255 100 258 C110 262 125 258 129 246 M184 244 C205 238 211 254 201 258 C191 261 177 258 172 246"
            fill={colors[2]}
          />
          <Path
            d="M150 250 C63 249 37 181 77 122 C82 115 85 115 89 124 Q94 136 105 134 C94 97 151 86 139 40 C136 28 141 26 153 32 C201 54 195 97 208 101 C215 104 220 93 222 89 C225 83 230 89 231 96 C238 126 216 131 229 153 C262 211 209 252 150 250Z"
            fill="url(#body)"
          />
          <Path
            d="M155 49 Q179 63 181 86"
            fill="none"
            stroke="#FFF8CE"
            strokeWidth="7"
            strokeLinecap="round"
            opacity={0.7}
          />
          <Path
            d="M152 233 C100 234 77 196 97 164 C105 151 128 153 144 128 Q149 118 157 128 C176 153 195 147 205 169 C223 210 190 233 152 233Z"
            fill="#FFF0CF"
          />
          <Ellipse
            cx="114"
            cy="194"
            rx="10"
            ry="5.5"
            fill="#FF9B86"
            opacity={0.69}
          />
          <Ellipse
            cx="188"
            cy="194"
            rx="10"
            ry="5.5"
            fill="#FF9B86"
            opacity={0.69}
          />
          {closed || (shine && !paused) ? (
            <Path
              d={
                shine && !closed
                  ? "M114 182 Q123 170 131 182 M170 182 Q179 170 187 182"
                  : "M114 180 Q123 190 131 180 M170 180 Q179 190 187 180"
              }
              fill="none"
              stroke={ink}
              strokeLinecap="round"
              strokeWidth="5"
            />
          ) : (
            <G fill={ink}>
              <Ellipse cx="123" cy="180" rx="5" ry="7" />
              <Ellipse cx="179" cy="180" rx="5" ry="7" />
            </G>
          )}
          <Path
            d={paused ? "M146 197 H156" : "M144 194 Q151 201 158 194"}
            stroke={ink}
            fill="none"
            strokeWidth="4"
            strokeLinecap="round"
          />
          {shine && (
            <G fill="#FFF7B1">
              <Path d={tip} transform="translate(202 52) scale(2.2)" />
              <Path d={tip} transform="translate(73 157) scale(1.4)" />
              <Path d={tip} transform="translate(233 142) scale(1.7)" />
            </G>
          )}
        </Svg>
      </Animated.View>
    </View>
  );
});
