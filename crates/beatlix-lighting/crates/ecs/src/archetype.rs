use std::sync::atomic::AtomicUsize;

use crate::{EcsComponent, EcsComponentId, EcsStorage, entity::EcsEntityId};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct EcsArchetypeId(usize);

impl EcsArchetypeId {
  #[inline]
  pub(crate) fn index(&self) -> usize {
    self.0
  }

  pub fn next() -> Self {
    Self(INTERNAL_ECS_ARCHETYPE_ID_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed))
  }
}

static INTERNAL_ECS_ARCHETYPE_ID_COUNTER: AtomicUsize = AtomicUsize::new(0);

pub trait EcsArchetype: Send + Sync + 'static {
  /// Return the globally unique ID for this archetype type (stable across program lifetime)
  fn get_id() -> EcsArchetypeId;

  /// List all component IDs that make up this archetype
  fn component_ids() -> Vec<EcsComponentId>;

  /// Move all component values into storage under the given entity
  fn write_to_storage(self, storage: &mut EcsStorage, entity_id: EcsEntityId);
}

/// Marker trait: archetype A contains component C
pub trait EcsArchetypeWithComponent<C: EcsComponent>: EcsArchetype {}
