import type {
  Ref,
} from 'vue';
import type {
  LightBlocker,
  LightEmitter,
  LightingResult,
  NormalizedRect,
} from '@beatlix/lighting';

export type LightBlockerConfig = Omit<LightBlocker, 'bounds'>;
export type LightSourceConfig = Omit<LightEmitter, 'bounds'>;

export interface RendererContext {
  containerRef: Ref<HTMLElement | null>;
  lighting: Ref<LightingResult>;
  registerLightSource: (config: LightSourceConfig) => RendererEntityId;
  registerLightBlocker: (config: LightBlockerConfig) => RendererEntityId;
  unregisterEntity: (id: RendererEntityId) => void;
  updateBounds: (
    id: RendererEntityId,
    bounds: NormalizedRect | undefined,
  ) => void;
}

export type RendererEntityId = symbol;
