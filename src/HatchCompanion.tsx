import { useEffect, useState } from 'react';
import { AccessibilityInfo, Image, View } from 'react-native';
import { atlas } from '../assets/hatch';

type State = 'idle' | 'working' | 'review' | 'confirm';
const animations: Record<State, { row: number; frames: number[] }> = {
  idle: { row: 0, frames: [280, 110, 110, 140, 140, 320] },
  working: { row: 7, frames: [120, 120, 120, 120, 120, 220] },
  review: { row: 8, frames: [150, 150, 150, 150, 150, 280] },
  confirm: { row: 6, frames: [150, 150, 150, 150, 150, 260] },
};

function Sprite({ state }: { state: State }) {
  const [frame, setFrame] = useState(0);
  const [reduceMotion, setReduceMotion] = useState(true);
  const { row, frames } = animations[state];

  useEffect(() => {
    let active = true;
    const subscription = AccessibilityInfo.addEventListener('reduceMotionChanged', setReduceMotion);
    void AccessibilityInfo.isReduceMotionEnabled().then(value => {
      if (active) setReduceMotion(value);
    }).catch(() => {});
    return () => { active = false; subscription.remove(); };
  }, []);

  useEffect(() => {
    if (reduceMotion) return;
    const timer = setTimeout(() => setFrame((frame + 1) % frames.length), frames[frame]);
    return () => clearTimeout(timer);
  }, [frame, frames, reduceMotion]);

  if (!atlas) return null;
  const width = 72;
  const height = 78;
  return (
    <View style={{ width, height, overflow: 'hidden' }} accessible={false}>
      <Image source={atlas} resizeMode="stretch" style={{
        position: 'absolute', width: width * 8, height: height * 9,
        left: -(reduceMotion ? 0 : frame) * width, top: -row * height,
      }} />
    </View>
  );
}

export function HatchCompanion({ state }: { state: State }) {
  return atlas ? <Sprite key={state} state={state} /> : null;
}
