export const FONT_SCALES: number[] = [0.9, 1.0, 1.15, 1.3];

export interface FontScaleChoice {
  value: number;
  label: string;
}

export const FONT_SCALE_CHOICES: FontScaleChoice[] = [
  { value: 0.9, label: '小' },
  { value: 1.0, label: '标准' },
  { value: 1.15, label: '大' },
  { value: 1.3, label: '特大' }
];

export function normalizeFontScale(value: number | undefined): number {
  if (value === undefined || !isFinite(value)) {
    return 1.0;
  }
  let best = FONT_SCALES[1];
  let diff = Math.abs(value - best);
  for (let i = 0; i < FONT_SCALES.length; i++) {
    const d = Math.abs(value - FONT_SCALES[i]);
    if (d < diff) {
      best = FONT_SCALES[i];
      diff = d;
    }
  }
  return best;
}
