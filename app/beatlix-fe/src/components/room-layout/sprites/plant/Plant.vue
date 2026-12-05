<script setup lang="ts">
import {
  useTemplateRef,
} from 'vue';
import PlantSvg from './assets/plant.svg?component';
import {
  useSceneEntity,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomPlant',
});

const elementRef = useTemplateRef<HTMLElement>('element');

useSceneEntity('plant', {
  depth: 0.07,
  opaque: true,
}, elementRef);
</script>

<template>
  <div ref="element">
    <PlantSvg class="w-full h-auto" />
  </div>
</template>
