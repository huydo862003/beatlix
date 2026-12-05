use std::sync::atomic::AtomicUsize;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct EcsComponentId(usize);

impl EcsComponentId {
  #[inline]
  pub(crate) fn index(&self) -> usize {
    self.0
  }

  pub fn next() -> Self {
    Self(INTERNAL_ECS_COMPONENT_ID_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed))
  }
}

static INTERNAL_ECS_COMPONENT_ID_COUNTER: AtomicUsize = AtomicUsize::new(0);

pub trait EcsComponent: Copy + Send + Sync + 'static {
  /// Return the globally unique ID for this component type (stable across program lifetime)
  fn get_id() -> EcsComponentId;
}
