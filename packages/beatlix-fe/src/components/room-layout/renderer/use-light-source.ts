import type {
  Ref, ShallowRef,
} from 'vue';
import {
  computed, onMounted, onUnmounted, shallowRef, watch,
} from 'vue';
import {
  useElementBounding,
} from '@vueuse/core';
import type {
  LightSourceConfig, RendererEntityId,
} from './provide-renderer';
import {
  useRendererContext,
} from './provide-renderer';

/** Register a directional light (infinitely far, parallel rays, e.g. moonlight/sunlight) */
export function useDirectionalLight (
  config: LightSourceConfig,
): ShallowRef<RendererEntityId | null> {
  const renderer = useRendererContext();
  const entityId = shallowRef<RendererEntityId | null>(null);

  onMounted(() => {
    entityId.value = renderer.registerLightSource(config);
  });
  onUnmounted(() => {
    if (entityId.value) renderer.unregisterEntity(entityId.value);
  });

  return entityId;
}

/** Register a point light */
export function useLightSource (
  config: LightSourceConfig,
  elementRef: Ref<HTMLElement | null>,
): ShallowRef<RendererEntityId | null> {
  const renderer = useRendererContext();
  const entityId = shallowRef<RendererEntityId | null>(null);

  onMounted(() => {
    entityId.value = renderer.registerLightSource(config);
  });
  onUnmounted(() => {
    if (entityId.value) renderer.unregisterEntity(entityId.value);
  });

  // Track normalized bounds relative to the renderer container
  const {
    containerRef,
  } = renderer;
  const elementBounds = useElementBounding(elementRef);
  const containerBounds = useElementBounding(containerRef);

  const bounds = computed(() => {
    if (
      containerBounds.width.value === 0
      || containerBounds.height.value === 0
    ) {
      return undefined;
    }

    return {
      left:
        (elementBounds.x.value - containerBounds.x.value)
        / containerBounds.width.value,
      top:
        (elementBounds.y.value - containerBounds.y.value)
        / containerBounds.height.value,
      width: elementBounds.width.value / containerBounds.width.value,
      height: elementBounds.height.value / containerBounds.height.value,
    };
  });

  watch(
    bounds,
    (value) => {
      if (entityId.value) {
        renderer.updateBounds(entityId.value, value);
      }
    },
    {
      immediate: true,
    },
  );

  return entityId;
}
