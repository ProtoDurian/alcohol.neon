import { LoadSkiaWeb } from '@shopify/react-native-skia/lib/module/web';

void LoadSkiaWeb({ locateFile: (file: string) => `/canvaskit/${file}` }).then(() => {
  require('./app');
});
