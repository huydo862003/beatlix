import type {
  InjectionKey, Ref,
} from 'vue';
import {
  computed, inject, provide, reactive, ref, watch,
} from 'vue';
import type {
  LightBlocker,
  LightEmitter,
  LightingResult,
  NormalizedRect,
  SceneInput,
} from '@beatlix/lighting';
import {
  computeLighting,
} from '@beatlix/lighting';
import type {
  LightBlockerConfig,
  LightSourceConfig,
  RendererContext,
  RendererEntityId,
} from './types';

const RENDERER_KEY: InjectionKey<RendererContext> = Symbol('renderer');

export function provideRenderer (containerRef: Ref<HTMLElement | null>): void {
  // Entity registries keyed by auto-generated symbols
  const lightSources = reactive(new Map<RendererEntityId, LightSourceConfig>());
  const lightBlockers = reactive(
    new Map<RendererEntityId, LightBlockerConfig>(),
  );
  const entityBounds = reactive(
    new Map<RendererEntityId, NormalizedRect | undefined>(),
  );

  // Collect registered entities with bounds
  const sceneInput = computed<SceneInput>(() => {
    const emitters: LightEmitter[] = [...lightSources.entries()].map(
      ([
        id,
        config,
      ]) => ({
        ...config,
        bounds: entityBounds.get(id),
      }),
    );

    // Only include blockers with known bounds
    const blockers: LightBlocker[] = [...lightBlockers.entries()].flatMap(
      ([
        id,
        config,
      ]) => {
        const bounds = entityBounds.get(id);

        return bounds === undefined
          ? []
          : [
            {
              ...config,
              bounds,
            },
          ];
      },
    );

    return {
      emitters,
      blockers,
    };
  });

  // Recompute lighting on scene changes (init handled by @beatlix/lighting)
  const lighting = ref<LightingResult>({
    shadows: [],
  });

  watch(sceneInput, async (scene) => {
    lighting.value = await computeLighting(scene);
  }, {
    immediate: true,
  });

  provide(RENDERER_KEY, {
    containerRef,
    lighting: lighting as Ref<LightingResult>,
    registerLightSource (config: LightSourceConfig): RendererEntityId {
      const id = Symbol('light-source');

      lightSources.set(id, config);

      return id;
    },
    registerLightBlocker (config: LightBlockerConfig): RendererEntityId {
      const id = Symbol('light-blocker');

      lightBlockers.set(id, config);

      return id;
    },
    unregisterEntity (id: RendererEntityId) {
      lightSources.delete(id);
      lightBlockers.delete(id);
      entityBounds.delete(id);
    },
    updateBounds (id: RendererEntityId, bounds: NormalizedRect | undefined) {
      entityBounds.set(id, bounds);
    },
  });
}

/** Inject the renderer context, throws if not provided */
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
