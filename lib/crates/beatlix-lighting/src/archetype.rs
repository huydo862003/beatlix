use super::component::{
  DirectionalEmitterComponent, OpaqueComponent, PointEmitterComponent, SceneEntityIdComponent,
  ScreenBoundsComponent, SurfaceComponent,
};

#[ecs_macros::archetype]
pub struct EmitterArchetype {
  pub scene_entity_id: SceneEntityIdComponent,
  pub bounds: ScreenBoundsComponent,
  pub emitter: DirectionalEmitterComponent,
}

#[ecs_macros::archetype]
pub struct PointEmitterArchetype {
  pub scene_entity_id: SceneEntityIdComponent,
  pub bounds: ScreenBoundsComponent,
  pub emitter: PointEmitterComponent,
}

#[ecs_macros::archetype]
pub struct OpaqueArchetype {
  pub scene_entity_id: SceneEntityIdComponent,
  pub bounds: ScreenBoundsComponent,
  pub opaque: OpaqueComponent,
}

#[ecs_macros::archetype]
pub struct SurfaceArchetype {
  pub scene_entity_id: SceneEntityIdComponent,
  pub bounds: ScreenBoundsComponent,
  pub surface: SurfaceComponent,
}
