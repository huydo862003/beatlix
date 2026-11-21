<script setup lang="ts">
import {
  useTemplateRef,
} from 'vue';
import CandleSvg from './assets/candle.svg?component';
import CandleBlownSvg from './assets/candle-blown.svg?component';
import {
  useSceneEntity,
} from '@/components/room-layout/renderer';

defineOptions({
  name: 'RoomCandle',
});

const {
  /** Whether the candle flame is blown out */
  blown = false,
} = defineProps<{
  /** Whether the candle flame is blown out */
  blown?: boolean;
}>();

const elementRef = useTemplateRef<HTMLElement>('element');

useSceneEntity('candle', {
  depth: 0.07,
  opaque: true,
  emitter: () => (blown
    ? undefined
    : {
      type: 'point' as const,
      color: [
        1.0,
        0.78,
        0.42,
        1.0,
      ],
      intensity: 0.35,
      radius: 0.35,
    }),
}, elementRef);
</script>

<template>
  <div ref="element">
    <CandleBlownSvg
      v-if="blown"
      class="w-full h-auto"
    />
    <CandleSvg
      v-else
      class="w-full h-auto"
    />
  </div>
</template>
