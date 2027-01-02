import { getEnum } from '@shopify/react-native-skia/lib/module/skia/web/Host';
import { JsiSkVertices } from '@shopify/react-native-skia/lib/module/skia/web/JsiSkVertices';

type Point = { x: number; y: number };
// Skia's browser half fails on an empty mesh, which the phone draws as nothing.
export function MakeVertices(
  kit: any,
  mode: number,
  at: Point[],
  from: Point[] | null,
  colors: Float32Array[] | null,
  indices: number[],
  isVolatile: boolean,
) {
  const flat = (points: Point[]) => points.flatMap(p => [p.x, p.y]);
  const tint = colors?.length ? new Float32Array(colors.flatMap(c => [...c])) : null;
  return new JsiSkVertices(
    kit,
    kit.MakeVertices(getEnum(kit, 'VertexMode', mode), flat(at), flat(from ?? []), tint, indices, isVolatile),
  );
}
