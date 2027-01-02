import {
  Circle,
  drawAsPicture,
  Group,
  LinearGradient,
  Shadow,
  type SkImage,
  Skia,
  vec,
} from '@shopify/react-native-skia';
import { useEffect, useState } from 'react';
import { PixelRatio } from 'react-native';

type Paper = { raised: SkImage; pressed: SkImage; shade: SkImage };
const cache = new Map<boolean, Promise<Paper | null>>();

function Disc({ dark, pressed }: { dark: boolean; pressed: boolean }) {
  const ink = dark ? '0,0,0' : '20,48,74';
  return (
    <Circle cx={24} cy={24} r={17.5}>
      <LinearGradient
        start={vec(24, 6)}
        end={vec(24, 42)}
        colors={dark ? ['#48485c', '#3f3f52'] : ['#fff', '#fffaee']}
      />
      {pressed ? (
        <>
          <Shadow dx={0} dy={0} blur={0.5} color="rgba(20,48,74,0.12)" />
          <Shadow inner dx={0} dy={2} blur={1.25} color={`rgba(${ink},${dark ? 0.24 : 0.09})`} />
        </>
      ) : (
        <>
          <Shadow dx={0} dy={1.5} blur={1.5} color={`rgba(${ink},${dark ? 0.5 : 0.28})`} />
          <Shadow inner dx={0} dy={3} blur={0.75} color={dark ? 'rgba(255,255,255,0.12)' : '#fff'} />
          <Shadow inner dx={0} dy={-3} blur={2} color={`rgba(${ink},${dark ? 0.14 : 0.05})`} />
        </>
      )}
    </Circle>
  );
}

// Rasterise the six soft shadows once at the phone's resolution. The tick
// only blends these three small images, even while the wash grows.
async function makePaper(dark: boolean): Promise<Paper | null> {
  const scale = PixelRatio.get();
  const size = Math.ceil(48 * scale);
  const surface = Skia.Surface.Make(size, size);
  if (!surface) return null;
  const canvas = surface.getCanvas();
  const image = async (layer: React.ReactElement) => {
    const picture = await drawAsPicture(<Group transform={[{ scale }]}>{layer}</Group>);
    canvas.clear(Skia.Color('transparent'));
    canvas.drawPicture(picture);
    picture.dispose();
    return surface.makeImageSnapshot();
  };
  try {
    const raised = await image(<Disc dark={dark} pressed={false} />);
    const pressed = await image(<Disc dark={dark} pressed />);
    const shade = await image(
      <Circle cx={24} cy={24} r={17.5} color="transparent">
        <Shadow inner dx={0} dy={2.5} blur={1.5} color={dark ? 'rgba(0,0,0,0.45)' : 'rgba(20,48,74,0.28)'} />
      </Circle>,
    );
    return { raised, pressed, shade };
  } finally {
    surface.dispose();
  }
}

export function usePencilPaper(dark: boolean) {
  const [paper, setPaper] = useState<{ dark: boolean; images: Paper }>();
  useEffect(() => {
    let pending = cache.get(dark);
    if (!pending) {
      pending = makePaper(dark).catch(() => null);
      cache.set(dark, pending);
    }
    let mounted = true;
    void pending.then(images => {
      if (mounted && images) setPaper({ dark, images });
    });
    return () => {
      mounted = false;
    };
  }, [dark]);
  return paper?.dark === dark ? paper.images : undefined;
}
