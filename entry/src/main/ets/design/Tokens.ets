import { curves } from '@kit.ArkUI';

/** R8 design tokens. Keep spacing, radii and motion in one place so pages do not drift. */
export class Space {
  static readonly xs: number = 4;
  static readonly sm: number = 8;
  static readonly md: number = 12;
  static readonly lg: number = 16;
  static readonly xl: number = 20;
  static readonly xxl: number = 24;
  static readonly xxxl: number = 32;
  static readonly page: number = 16;
}

export class Radius {
  static readonly tiny: number = 8;
  static readonly input: number = 18;
  static readonly card: number = 22;
  static readonly hero: number = 26;
  static readonly sheet: number = 28;
  static readonly pill: number = 999;
}

export class Type {
  static readonly display: number = 28;
  static readonly title: number = 22;
  static readonly card: number = 17;
  static readonly cardTitle: number = 17;
  static readonly body: number = 15;
  static readonly small: number = 13;
  static readonly caption: number = 12;
}

/** Motion presets: quick press response, standard UI spring, and softer sheet/card spring. */
export class Motion {
  static readonly press: number = 110;
  static readonly fast: number = 180;
  static readonly normal: number = 240;
  static readonly slow: number = 340;
  static readonly spring: object = curves.springMotion(0.3, 0.78, 0.18);
  static readonly softSpring: object = curves.springMotion(0.42, 0.72, 0.24);
  static readonly gentleSpring: object = curves.springMotion(0.55, 0.8, 0.28);
  static readonly easeOut: object = curves.cubicBezierCurve(0.2, 0.8, 0.2, 1.0);
}
