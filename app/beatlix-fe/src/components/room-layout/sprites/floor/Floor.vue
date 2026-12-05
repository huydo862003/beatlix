<script setup lang="ts">
import {
  useTemplateRef,
} from 'vue';
import FloorSvg from './assets/floor.svg?component';
import {
  useSceneEntity,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomFloor',
});

const floorRef = useTemplateRef<HTMLElement>('floor');

useSceneEntity('floor', {
  depth: 0,
  depthFar: 0.6,
  surface: {
    normal: [
      0,
      -1,
      0,
    ],
    baseReflectance: 0.6,
  },
}, floorRef);
</script>

<template>
  <div
    ref="floor"
    class="w-full h-full"
  >
    <FloorSvg class="w-full h-full" />
  </div>
</template>
