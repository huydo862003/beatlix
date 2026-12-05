import type {
  Ref,
} from 'vue';
import type {
  EmitterConfig,
  LightingOutput,
  OpaqueConfig,
  Rect2D,
  SurfaceConfig,
} from '@beatlix/lighting';

export interface RendererContext {
  containerRef: Ref<HTMLElement | null>;
  containerSize: Ref<{
    width: number;
    height: number;
  }>;
  lighting: Ref<LightingOutput>;
  updateEntity: (id: string, config: SceneEntityConfig) => void;
  removeEntity: (id: string) => void;
}

export interface SceneEntityConfig {
  bounds: Rect2D;
  depth: number;
  depthFar?: number;
  emitter?: EmitterConfig;
  opaque?: OpaqueConfig;
  surface?: SurfaceConfig;
}
