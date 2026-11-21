<script setup lang="ts">
import {
  useTemplateRef,
} from 'vue';
import {
  useLightBlocker,
} from '../../renderer';
import PlantSvg from './assets/plant.svg?component';

defineOptions({
  name: 'RoomPlant',
});

const elementRef = useTemplateRef<HTMLElement>('element');

useLightBlocker(elementRef, {
  depth: 0.1,
});
</script>

<template>
  <div ref="element">
    <PlantSvg class="w-full h-auto" />
  </div>
</template>
