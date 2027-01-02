import { JsiSkCanvas } from '@shopify/react-native-skia/lib/module/skia/web/JsiSkCanvas';
import { LoadSkiaWeb } from '@shopify/react-native-skia/lib/module/web';

// In a browser Skia draws an SVG at the file's own size; on a phone at the size asked for.
const drawSvg = JsiSkCanvas.prototype.drawSvg;
JsiSkCanvas.prototype.drawSvg = function (svg, width, height) {
  this.ref.save();
  if (width && height) this.ref.scale(width / svg.ref.width, height / svg.ref.height);
  drawSvg.call(this, svg);
  this.ref.restore();
};

void LoadSkiaWeb({ locateFile: (file: string) => `/canvaskit/${file}` }).then(() => {
  require('./app');
});
