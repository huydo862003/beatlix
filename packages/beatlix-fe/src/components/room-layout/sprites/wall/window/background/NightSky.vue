<script setup lang="ts">
import {
  type Ref, inject,
} from 'vue';
import {
  useSceneEntity,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomNightSky',
});

const windowFrameRef = inject<Ref<HTMLElement | null>>('windowFrameRef');

/* Moon at upper-right: light goes left, down, into room */
useSceneEntity('moon', {
  depth: 0,
  emitter: {
    type: 'directional',
    color: [
      0.93,
      0.85,
      0.64,
      1.0,
    ],
    intensity: 0.25,
    direction: [
      -0.3,
      0.8,
      0.4,
    ],
  },
}, windowFrameRef);
</script>

<template>
  <div class="absolute inset-0 bg-[#1D2057]">
    <slot name="moon" />
    <slot name="weather" />
    <slot name="skyline" />
  </div>
</template>
