import { useEffect, useRef, useState } from "react";
import {
  AppState,
  Platform,
  ScrollView,
  type LayoutChangeEvent,
  type PressableProps,
  type ScrollViewProps,
  type ViewStyle,
  useWindowDimensions,
} from "react-native";
import { dragOffset, dropSlot, previewSlot, type Cell } from "./projectGrid";
import type { homeProjects } from "./projects";

type Point = { pageX: number; pageY: number };
type Grip = {
  from: number;
  to: number;
  start: Point;
  point: Point;
  scrollY: number;
  cells: Cell[];
  lifted: boolean;
};
type Preview = {
  from: number;
  to: number;
  x: number;
  y: number;
  cells: Cell[];
};
const web = Platform.OS === "web";
const holdMs = 320;
const slop = 10;

export function useProjectDrag(
  projects: ReturnType<typeof homeProjects>,
  columns: number,
  move: (id: string, target: string) => void,
) {
  const scroll = useRef<React.ComponentRef<typeof ScrollView>>(null);
  const bounds = useRef({ y: 0, height: 0, content: 0, top: 0 });
  const cells = useRef<Cell[]>([]);
  const grip = useRef<Grip | null>(null);
  const hold = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  // A synthesized click may follow touchend. Don't suppress future keyboard/VoiceOver actions.
  const ignoreClickUntil = useRef(0);
  const [preview, show] = useState<Preview | null>(null);
  const { width, height, fontScale } = useWindowDimensions();

  function paint(g: Grip) {
    const x = dragOffset(g.cells, g.from, g.start.pageX, g.point.pageX, width);
    const y = g.point.pageY - g.start.pageY + bounds.current.y - g.scrollY;
    g.to = dropSlot(g.cells, g.from, x, y);
    show({ from: g.from, to: g.to, x, y, cells: g.cells });
  }
  function lift(g: Grip) {
    if (grip.current !== g || g.lifted) return;
    g.lifted = true;
    paint(g);
  }
  function down(from: number, p: Point) {
    clearTimeout(hold.current);
    ignoreClickUntil.current = 0;
    if (projects.length < 2) return;
    const slots = cells.current.slice(0, projects.length);
    if (!projects.every((_, i) => slots[i]?.width)) return;
    const start = { pageX: p.pageX, pageY: p.pageY };
    const g: Grip = {
      from,
      to: from,
      start,
      point: start,
      scrollY: bounds.current.y,
      cells: slots,
      lifted: false,
    };
    grip.current = g;
    hold.current = setTimeout(() => lift(g), holdMs);
  }
  function drag(p: Point, mouse = false) {
    const g = grip.current;
    if (!g) return;
    g.point = { pageX: p.pageX, pageY: p.pageY };
    if (!g.lifted) {
      if (Math.hypot(p.pageX - g.start.pageX, p.pageY - g.start.pageY) < slop)
        return;
      if (mouse) lift(g);
      else cancel(); // A finger moving before the hold threshold is scrolling.
      return;
    }
    paint(g);
  }
  function end(commit: boolean) {
    clearTimeout(hold.current);
    const g = grip.current;
    grip.current = null;
    if (!g?.lifted) return;
    ignoreClickUntil.current = Date.now() + 450;
    show(null);
    if (commit && g.from !== g.to) move(projects[g.from].id, projects[g.to].id);
  }
  function cancel() {
    if (grip.current) ignoreClickUntil.current = Date.now() + 450;
    end(false);
  }
  useEffect(() => {
    const sub = AppState.addEventListener("change", (state) => {
      if (state !== "active") cancel();
    });
    return () => {
      sub.remove();
      clearTimeout(hold.current);
      grip.current = null;
    };
  }, []);
  useEffect(() => {
    if (grip.current) cancel();
  }, [projects, columns, width, height, fontScale]);

  const moving = !!preview;
  useEffect(() => {
    if (!moving) return;
    // Keep the lifted project under the finger when dragging across several screens.
    const timer = setInterval(() => {
      const g = grip.current,
        b = bounds.current;
      if (!g?.lifted || b.content <= b.height) return;
      const y = g.point.pageY - b.top;
      const step = y < 60 ? -10 : y > b.height - 60 ? 10 : 0;
      const next = Math.max(0, Math.min(b.content - b.height, b.y + step));
      if (next === b.y) return;
      b.y = next;
      scroll.current?.scrollTo({ y: next, animated: false });
      paint(g);
    }, 24);
    return () => clearInterval(timer);
  }, [moving]);

  useEffect(() => {
    if (!web) return;
    // iOS Safari needs a non-passive listener in place before the gesture starts.
    const stopScroll = (event: TouchEvent) => {
      if (grip.current?.lifted && event.cancelable) event.preventDefault();
    };
    const lost = () => {
      if (grip.current) cancel();
    };
    window.addEventListener("touchmove", stopScroll, { passive: false });
    window.addEventListener("blur", lost);
    return () => {
      window.removeEventListener("touchmove", stopScroll);
      window.removeEventListener("blur", lost);
    };
  }, []);

  const scrollProps: ScrollViewProps & { ref: typeof scroll } = {
    ref: scroll,
    scrollEnabled: !moving,
    scrollEventThrottle: 16,
    onScroll: (e) => {
      if (!grip.current?.lifted)
        bounds.current.y = e.nativeEvent.contentOffset.y;
    },
    onContentSizeChange: (_, h) => {
      bounds.current.content = h;
    },
    onLayout: (e: LayoutChangeEvent) => {
      bounds.current.height = e.nativeEvent.layout.height;
      scroll.current?.measureInWindow?.((_, y) => {
        bounds.current.top = y;
      });
    },
  };
  function position(i: number): ViewStyle | undefined {
    if (!preview) return;
    const { from, to, x, y, cells } = preview;
    const wide = cells[i].width > cells[0].width * 1.5;
    // Keep the measured drop slots stable and fit the wide tile into a single column.
    const narrow = wide
      ? {
          flexBasis: cells[0].width,
          flexGrow: 0,
          height: cells[i].height,
          overflow: "hidden" as const,
        }
      : {};
    if (i === from)
      return {
        ...narrow,
        zIndex: 10,
        elevation: 8,
        transform: [
          { translateX: wide ? x + (cells[i].width - cells[0].width) / 2 : x },
          { translateY: y },
          { scale: 1.04 },
        ],
      };
    const dest = previewSlot(i, from, to);
    if (dest === i) return;
    return {
      ...narrow,
      transform: [
        { translateX: cells[dest].x - cells[i].x },
        { translateY: cells[dest].y - cells[i].y },
      ],
    };
  }
  function bind(i: number, start: () => void): PressableProps {
    const relocate = (delta: number) => {
      const target = projects[i + delta];
      if (target) move(projects[i].id, target.id);
    };
    return {
      onLayout: (e) => {
        cells.current[i] = e.nativeEvent.layout;
      },
      onTouchStart: ({ nativeEvent: e }) => {
        if (e.touches.length === 1) down(i, e.touches[0]);
        else cancel();
      },
      onTouchMove: ({ nativeEvent: e }) => {
        if (e.touches.length === 1) drag(e.touches[0]);
        else cancel();
      },
      onTouchEnd: () => end(true),
      onTouchCancel: cancel,
      ...(web && {
        onPointerDown: (e) => {
          const p = e.nativeEvent;
          if (p.pointerType !== "mouse" || p.button !== 0) return;
          (e.currentTarget as unknown as HTMLElement).setPointerCapture(
            p.pointerId,
          );
          down(i, p);
        },
        onPointerMove: (e) => {
          if (e.nativeEvent.pointerType === "mouse") drag(e.nativeEvent, true);
        },
        onPointerUp: (e) => {
          if (e.nativeEvent.pointerType === "mouse") end(true);
        },
        onPointerCancel: cancel,
      }),
      accessibilityHint:
        projects.length > 1
          ? "길게 누르고 끌어서 순서를 바꿀 수 있어요."
          : undefined,
      accessibilityActions: [
        ...(i > 0 ? [{ name: "earlier", label: "앞으로 이동" }] : []),
        ...(i + 1 < projects.length
          ? [{ name: "later", label: "뒤로 이동" }]
          : []),
      ],
      onAccessibilityAction: (e) => {
        if (e.nativeEvent.actionName === "earlier") relocate(-1);
        if (e.nativeEvent.actionName === "later") relocate(1);
      },
      onPress: () => {
        if (Date.now() >= ignoreClickUntil.current && !grip.current?.lifted)
          start();
      },
    };
  }
  return { scrollProps, bind, position, preview };
}
