import type {
  Shape2D,
} from '@beatlix/lighting';

/**
 * Extract typed Shape2D primitives from an SVG element in normalized [0, 1] viewBox coordinates
 * Tessellation and geometry processing are delegated to the lighting engine
 */
export function extractSvgShapes (element: HTMLElement): Shape2D[] {
  const svg = element.querySelector('svg');

  if (!svg) return [];

  const viewBox = svg.viewBox.baseVal;

  if (!viewBox || viewBox.width === 0 || viewBox.height === 0) return [];

  const shapes: Shape2D[] = [];
  const elements = svg.querySelectorAll('path, rect, circle, ellipse, polygon, polyline, line');

  for (const node of elements) {
    // Skip translucent decorative elements such as contact shadows and smoke wisps
    const opacityAttribute = node.getAttribute('opacity');

    if (opacityAttribute !== null && Number.parseFloat(opacityAttribute) < 0.5) {
      continue;
    }

    const extracted = extractElementShape(node as SVGGraphicsElement, viewBox);

    if (extracted) {
      shapes.push(extracted);
    }
  }

  return shapes;
}

/** Extract the shape of the SVG element tagged with data-surface (the light receiving face) */
export function extractSvgSurfaceShape (element: HTMLElement): Shape2D | undefined {
  const svg = element.querySelector('svg');
  const tagged = svg?.querySelector('[data-surface]');

  if (!svg || !tagged) return undefined;

  const viewBox = svg.viewBox.baseVal;

  if (!viewBox || viewBox.width === 0 || viewBox.height === 0) return undefined;

  return extractElementShape(tagged as SVGGraphicsElement, viewBox);
}

function extractElementShape (
  shape: SVGGraphicsElement,
  viewBox: SVGRect,
): Shape2D | undefined {
  const tag = shape.tagName.toLowerCase();
  const normalizeX = (value: number) => (value - viewBox.x) / viewBox.width;
  const normalizeY = (value: number) => (value - viewBox.y) / viewBox.height;

  // Map SVG circle elements to normalized ellipses to preserve non-square viewBox aspect
  if (tag === 'circle') {
    const circle = shape as SVGCircleElement;
    const radius = circle.r.baseVal.value;

    return {
      type: 'ellipse',
      centerX: normalizeX(circle.cx.baseVal.value),
      centerY: normalizeY(circle.cy.baseVal.value),
      radiusX: radius / viewBox.width,
      radiusY: radius / viewBox.height,
    };
  }

  if (tag === 'ellipse') {
    const ellipse = shape as SVGEllipseElement;

    return {
      type: 'ellipse',
      centerX: normalizeX(ellipse.cx.baseVal.value),
      centerY: normalizeY(ellipse.cy.baseVal.value),
      radiusX: ellipse.rx.baseVal.value / viewBox.width,
      radiusY: ellipse.ry.baseVal.value / viewBox.height,
    };
  }

  if (tag === 'rect') {
    const rect = shape as SVGRectElement;

    return {
      type: 'rect',
      left: normalizeX(rect.x.baseVal.value),
      top: normalizeY(rect.y.baseVal.value),
      width: rect.width.baseVal.value / viewBox.width,
      height: rect.height.baseVal.value / viewBox.height,
    };
  }

  if (tag === 'polygon') {
    const polygon = shape as SVGPolygonElement;
    const points: [number, number][] = [];

    for (let index = 0; index < polygon.points.length; index++) {
      const point = polygon.points.getItem(index);

      points.push([
        normalizeX(point.x),
        normalizeY(point.y),
      ]);
    }

    if (3 <= points.length) {
      return {
        type: 'polygon',
        points,
      };
    }

    return undefined;
  }

  if (tag === 'path') {
    return extractPathShape(shape as SVGPathElement, viewBox);
  }

  // Fallback for polygon, polyline, or line using bounding box
  const bbox = shape.getBBox?.();

  if (!bbox || bbox.width === 0 || bbox.height === 0) return undefined;

  return {
    type: 'rect',
    left: normalizeX(bbox.x),
    top: normalizeY(bbox.y),
    width: bbox.width / viewBox.width,
    height: bbox.height / viewBox.height,
  };
}

function extractPathShape (
  path: SVGPathElement,
  viewBox: SVGRect,
): Shape2D | undefined {
  const length = path.getTotalLength();

  if (length < 1) return undefined;

  const sampleCount = Math.min(20, Math.max(6, Math.ceil(length / 8)));
  const points: [number, number][] = [];
  const isStrokedOnly = path.getAttribute('fill') === 'none';
  const divisor = isStrokedOnly ? sampleCount - 1 : sampleCount;

  // Sample path vertices in normalized viewBox coordinates
  for (let index = 0; index < sampleCount; index++) {
    const point = path.getPointAtLength((index / divisor) * length);

    points.push([
      (point.x - viewBox.x) / viewBox.width,
      (point.y - viewBox.y) / viewBox.height,
    ]);
  }

  if (isStrokedOnly) {
    const strokeWidth = Number.parseFloat(path.getAttribute('stroke-width') ?? '2');
    const normWidth = strokeWidth / Math.min(viewBox.width, viewBox.height);

    return {
      type: 'polyline',
      points,
      width: normWidth,
    };
  }

  return {
    type: 'polygon',
    points,
  };
}
