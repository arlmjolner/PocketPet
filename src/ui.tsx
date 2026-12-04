import React, { type ReactNode } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';

export const palette = {
  canvas: '#101916', panel: '#192721', ink: '#F4F1E7', muted: '#B4C3B6',
  line: '#35453C', accent: '#AAE6B8', onAccent: '#101916', alert: '#FFD4A4',
};

export function Copy({ children, muted = false, selectable = false }: {
  children: ReactNode; muted?: boolean; selectable?: boolean;
}) {
  return <Text selectable={selectable} style={muted ? styles.muted : styles.body}>{children}</Text>;
}

export function Heading({ children }: { children: ReactNode }) {
  return <Text accessibilityRole="header" style={styles.heading}>{children}</Text>;
}

export function Title({ children }: { children: ReactNode }) {
  return <Text accessibilityRole="header" style={styles.title}>{children}</Text>;
}

export function Card({ children }: { children: ReactNode }) {
  return <View style={styles.card}>{children}</View>;
}

export function Action({ label, onPress, disabled = false, tone = 'secondary' }: {
  label: string; onPress: () => void; disabled?: boolean; tone?: 'primary' | 'secondary' | 'quiet';
}) {
  return <Pressable accessibilityRole="button" accessibilityState={{ disabled }}
    disabled={disabled} onPress={onPress} style={({ pressed }) => [
      styles.action, tone === 'primary' && styles.primary, tone === 'quiet' && styles.quiet,
      (pressed || disabled) && styles.dimmed,
    ]}>
    <Text style={[styles.actionText, tone === 'primary' && styles.onPrimary]}>{label}</Text>
  </Pressable>;
}

export function Selector<T extends string>({ choices, value, onChange, disabled = false }: {
  choices: ReadonlyArray<{ value: T; label: string }>; value: T; onChange: (value: T) => void; disabled?: boolean;
}) {
  return <View accessibilityRole="tablist" style={styles.selector}>
    {choices.map(choice => {
      const selected = choice.value === value;
      return <Pressable key={choice.value} accessibilityRole="tab"
        accessibilityState={{ selected, disabled }} disabled={disabled}
        onPress={() => onChange(choice.value)}
        style={[styles.tab, selected && styles.selected, disabled && styles.dimmed]}>
        <Text style={[styles.actionText, selected && styles.onPrimary]}>{choice.label}</Text>
      </Pressable>;
    })}
  </View>;
}

export function TaskRow({ title, detail, done, onPress, disabled = false }: {
  title: string; detail?: string; done: boolean; onPress: () => void; disabled?: boolean;
}) {
  return <Pressable accessibilityRole="checkbox" accessibilityLabel={detail ? title + ', ' + detail : title}
    accessibilityState={{ checked: done, disabled }} disabled={disabled}
    onPress={onPress} style={({ pressed }) => [styles.task, (pressed || disabled) && styles.dimmed]}>
    <View style={[styles.check, done && styles.selected]}>
      {done && <Text style={styles.onPrimary}>✓</Text>}
    </View>
    <View style={styles.taskCopy}><Copy>{title}</Copy>{!!detail && <Copy muted>{detail}</Copy>}</View>
  </Pressable>;
}

export const styles = StyleSheet.create({
  body: { color: palette.ink, fontSize: 16 },
  muted: { color: palette.muted, fontSize: 14 },
  heading: { color: palette.ink, fontSize: 21, fontWeight: '700' },
  title: { color: palette.ink, fontSize: 37, fontWeight: '800', letterSpacing: -1.1 },
  card: { backgroundColor: palette.panel, borderRadius: 16, padding: 16, gap: 10 },
  action: { minHeight: 44, alignItems: 'center', justifyContent: 'center', borderWidth: 1,
    borderColor: palette.line, paddingVertical: 9, paddingHorizontal: 13, borderRadius: 11 },
  primary: { backgroundColor: palette.accent, borderColor: palette.accent },
  quiet: { borderColor: 'transparent' },
  actionText: { color: palette.accent, fontSize: 15, fontWeight: '700', textAlign: 'center' },
  onPrimary: { color: palette.onAccent, fontWeight: '800' },
  dimmed: { opacity: 0.62 },
  selector: { flexDirection: 'row', backgroundColor: palette.panel, borderRadius: 14, padding: 4, gap: 4 },
  tab: { flex: 1, minHeight: 44, padding: 6, alignItems: 'center', justifyContent: 'center', borderRadius: 10 },
  selected: { backgroundColor: palette.accent },
  task: { minHeight: 50, flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 8,
    borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: palette.line },
  check: { width: 23, height: 23, borderRadius: 8, borderWidth: 1, borderColor: palette.accent,
    alignItems: 'center', justifyContent: 'center' },
  taskCopy: { flex: 1, gap: 3 },
  field: { minHeight: 50, color: palette.ink, backgroundColor: palette.panel, borderWidth: 1,
    borderColor: palette.line, borderRadius: 12, padding: 13, fontSize: 16 },
  editor: { minHeight: 138, textAlignVertical: 'top' },
  row: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 8 },
  alert: { color: palette.alert, fontSize: 14 },
});
