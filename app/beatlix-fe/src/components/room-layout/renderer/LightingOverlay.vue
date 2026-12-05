<script setup lang="ts">
import {
  computed,
} from 'vue';
import type {
  LightFill,
} from '@beatlix/lighting';
import {
  useRendererContext,
} from './provide-renderer';

defineOptions({
  name: 'LightingOverlay',
});

const {
  containerSize,
  lighting,
} = useRendererContext();

const viewBoxWidth = computed(() => Math.max(1, Math.round(containerSize.value.width)));
const viewBoxHeight = computed(() => Math.max(1, Math.round(containerSize.value.height)));
const scaleMin = computed(() => Math.min(viewBoxWidth.value, viewBoxHeight.value));

function formatBlur (blur: number): string {
  return (blur * scaleMin.value).toFixed(2);
}

function formatColor (color: [number, number, number, number]): string {
  const red = Math.round(color[0] * 255);
  const green = Math.round(color[1] * 255);
  const blue = Math.round(color[2] * 255);

  return `rgba(${red},${green},${blue},${color[3].toFixed(4)})`;
}

function formatFill (fill: LightFill, surfaceIndex: number, lightIndex: number): string {
  if (fill.type === 'radial') {
    return `url(#light-radial-${surfaceIndex}-${lightIndex})`;
  }

  return formatColor(fill.color);
}

function formatPoints (polygon: [number, number][]): string {
  const width = viewBoxWidth.value;
  const height = viewBoxHeight.value;

  return polygon
    .map(([
      pointX,
      pointY,
    ]) => `${(pointX * width).toFixed(2)},${(pointY * height).toFixed(2)}`)
    .join(' ');
}
</script>

<template>
  <svg
    v-if="lighting && 0 < containerSize.width && 0 < containerSize.height"
    :viewBox="`0 0 ${viewBoxWidth} ${viewBoxHeight}`"
    class="absolute inset-0 w-full h-full"
    aria-hidden="true"
  >
    <defs>
      <template
        v-for="(surface, surfaceIndex) in lighting.surfaces"
        :key="surface.entityId"
      >
        <template
          v-for="(light, lightIndex) in surface.lights"
          :key="lightIndex"
        >
          <radialGradient
            v-if="light.fill.type === 'radial'"
            :id="`light-radial-${surfaceIndex}-${lightIndex}`"
            gradientUnits="userSpaceOnUse"
            :cx="light.fill.centerX * viewBoxWidth"
            :cy="light.fill.centerY * viewBoxHeight"
            :r="light.fill.radius * scaleMin"
          >
            <stop
              offset="0%"
              :stop-color="formatColor(light.fill.innerColor)"
            />
            <stop
              offset="100%"
              :stop-color="formatColor(light.fill.outerColor)"
            />
          </radialGradient>

          <filter
            v-if="0 < light.edgeBlurRadius"
            :id="`light-edge-blur-${surfaceIndex}-${lightIndex}`"
            filterUnits="userSpaceOnUse"
            :x="-viewBoxWidth * 0.1"
            :y="-viewBoxHeight * 0.1"
            :width="viewBoxWidth * 1.2"
            :height="viewBoxHeight * 1.2"
          >
            <feGaussianBlur :stdDeviation="formatBlur(light.edgeBlurRadius)" />
          </filter>

          <filter
            v-for="(layer, layerIndex) in light.shadowLayers"
            :id="`shadow-blur-${surfaceIndex}-${lightIndex}-${layerIndex}`"
            :key="`blur-${layerIndex}`"
            filterUnits="userSpaceOnUse"
            :x="-viewBoxWidth * 0.1"
            :y="-viewBoxHeight * 0.1"
            :width="viewBoxWidth * 1.2"
            :height="viewBoxHeight * 1.2"
          >
            <feGaussianBlur :stdDeviation="formatBlur(layer.blur)" />
          </filter>

          <mask
            :id="`light-mask-${surfaceIndex}-${lightIndex}`"
            maskUnits="userSpaceOnUse"
            x="0"
            y="0"
            :width="viewBoxWidth"
            :height="viewBoxHeight"
          >
            <rect
              :width="viewBoxWidth"
              :height="viewBoxHeight"
              fill="white"
            />
            <g
              v-for="(layer, layerIndex) in light.shadowLayers"
              :key="layerIndex"
              :filter="0 < layer.blur ? `url(#shadow-blur-${surfaceIndex}-${lightIndex}-${layerIndex})` : undefined"
            >
              <polygon
                v-for="(polygon, polygonIndex) in layer.polygons"
                :key="polygonIndex"
                :points="formatPoints(polygon)"
                fill="black"
              />
            </g>
            <polygon
              v-for="(cutout, cutoutIndex) in surface.foregroundCutouts"
              :key="`cutout-${cutoutIndex}`"
              :points="formatPoints(cutout)"
              fill="black"
            />
          </mask>
        </template>
      </template>
    </defs>

    <template
      v-for="(surface, surfaceIndex) in lighting.surfaces"
      :key="surface.entityId"
    >
      <polygon
        v-for="(light, lightIndex) in surface.lights"
        :key="lightIndex"
        :points="formatPoints(light.litPolygon)"
        :fill="formatFill(light.fill, surfaceIndex, lightIndex)"
        :mask="`url(#light-mask-${surfaceIndex}-${lightIndex})`"
        :filter="0 < light.edgeBlurRadius ? `url(#light-edge-blur-${surfaceIndex}-${lightIndex})` : undefined"
        class="mix-blend-screen"
      />
    </template>
  </svg>
</template>
