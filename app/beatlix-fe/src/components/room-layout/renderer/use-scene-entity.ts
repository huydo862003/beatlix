import type {
  MaybeRefOrGetter,
  Ref,
} from 'vue';
import {
  computed, onUnmounted, toValue, watchEffect,
} from 'vue';
import {
  useElementBounding,
} from '@vueuse/core';
import type {
  EmitterConfig, OpaqueConfig, Rect2D, SurfaceConfig,
} from '@beatlix/lighting';
import {
  useRendererContext,
} from './provide-renderer';
import {
  extractSvgShapes, extractSvgSurfaceShape,
} from './extract-svg-shapes';

export interface EntityConfig {
  depth: number;
  depthFar?: number;
  emitter?: MaybeRefOrGetter<EmitterConfig | undefined>;
  /** True extracts occluder shapes from the element SVG, an object overrides them */
  opaque?: true | OpaqueConfig;
  /** Surface shape defaults to the SVG element tagged with data-surface */
  surface?: MaybeRefOrGetter<SurfaceConfig | undefined>;
}

const EMPTY_BOUNDS: Rect2D = {
  left: 0,
  top: 0,
  width: 0,
  height: 0,
};

/** Register a scene entity, tracking the element bounds when an element is given */
export function useSceneEntity (
  id: string,
  config: EntityConfig,
  elementRef?: Ref<HTMLElement | null>,
) {
  const renderer = useRendererContext();
  const normalizedBounds = useNormalizedBounds(elementRef, renderer.containerRef);

  watchEffect(() => {
    const bounds = elementRef ? normalizedBounds.value : EMPTY_BOUNDS;

    if (!bounds) return;

    const element = elementRef?.value ?? undefined;
    const surface = toValue(config.surface);

    renderer.updateEntity(id, {
      bounds,
      depth: config.depth,
      depthFar: config.depthFar,
      emitter: toValue(config.emitter),
      opaque: resolveOpaque(config.opaque, element),
      surface: surface && element
        ? {
          ...surface,
          shape: surface.shape ?? extractSvgSurfaceShape(element),
        }
        : surface,
    });
  });

  onUnmounted(() => renderer.removeEntity(id));
}

function resolveOpaque (
  opaque: EntityConfig['opaque'],
  element: HTMLElement | undefined,
): OpaqueConfig | undefined {
  if (opaque === undefined) return undefined;

  if (opaque !== true) return opaque;

  const shapes = element ? extractSvgShapes(element) : [];

  return {
    shapes: 0 < shapes.length ? shapes : undefined,
  };
}

/** Shared helper: normalized [0,1] bounds relative to container */
function useNormalizedBounds (
  elementRef: Ref<HTMLElement | null> | undefined,
  containerRef: Ref<HTMLElement | null>,
) {
  const elementBounds = useElementBounding(elementRef);
  const containerBounds = useElementBounding(containerRef);

  return computed(() => {
    if (containerBounds.width.value === 0 || containerBounds.height.value === 0) {
      return undefined;
    }

    return {
      left: (elementBounds.x.value - containerBounds.x.value) / containerBounds.width.value,
      top: (elementBounds.y.value - containerBounds.y.value) / containerBounds.height.value,
      width: elementBounds.width.value / containerBounds.width.value,
      height: elementBounds.height.value / containerBounds.height.value,
    };
  });
}
