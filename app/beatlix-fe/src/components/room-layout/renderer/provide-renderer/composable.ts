import type {
  InjectionKey, Ref,
} from 'vue';
import {
  computed, inject, provide, reactive, ref, watch,
} from 'vue';
import {
  useElementBounding,
} from '@vueuse/core';
import type {
  CameraConfig, LightingOutput, SceneInput,
} from '@beatlix/lighting';
import {
  computeLighting,
} from '@beatlix/lighting';
import type {
  RendererContext, SceneEntityConfig,
} from './types';

const RENDERER_KEY: InjectionKey<RendererContext> = Symbol('renderer');

const EMPTY_OUTPUT: LightingOutput = {
  surfaces: [],
};

export function provideRenderer (
  containerRef: Ref<HTMLElement | null>,
  camera?: CameraConfig,
): void {
  const entities = reactive(new Map<string, SceneEntityConfig>());
  const containerBounds = useElementBounding(containerRef);

  const containerSize = computed(() => ({
    width: containerBounds.width.value,
    height: containerBounds.height.value,
  }));

  function updateEntity (id: string, config: SceneEntityConfig) {
    entities.set(id, config);
  }

  function removeEntity (id: string) {
    entities.delete(id);
  }

  // Assemble declarative scene snapshot for the lighting engine
  const sceneInput = computed<SceneInput>(() => ({
    camera,
    entities: [...entities.entries()].map(([
      id,
      config,
    ]) => ({
      id,
      ...config,
    })),
  }));

  const lighting = ref<LightingOutput>(EMPTY_OUTPUT);

  watch(sceneInput, async (scene) => {
    lighting.value = await computeLighting(scene);
  }, {
    immediate: true,
  });

  provide(RENDERER_KEY, {
    containerRef,
    containerSize,
    lighting: lighting as Ref<LightingOutput>,
    updateEntity,
    removeEntity,
  });
}

export function useRendererContext (): RendererContext {
  return inject(
    RENDERER_KEY,
    (): never => {
      throw new Error(
        'renderer composable called without a provideRenderer ancestor',
      );
    },
    true,
  );
}
