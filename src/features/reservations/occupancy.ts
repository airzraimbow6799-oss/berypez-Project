/**
 * Cuánto tiempo ocupa su lugar una reserva. Lo usan la web y el panel, y la misma regla está en
 * la base de datos (`private.create_reservation`): si cambia aquí, hay que cambiarlo allá con
 * una migración.
 */

export const SLOT_MINUTES = 30;

/** Duración estimada de una visita. Valor de ejemplo hasta que el local confirme el suyo. */
export const RESERVATION_MINUTES = 90;

const MINUTE = 60_000;

/** ¿Una reserva que empieza en `start` está en el local durante la franja que empieza en `slot`? */
export const isSeatedAt = (start: number, slot: number): boolean =>
  start < slot + SLOT_MINUTES * MINUTE && start + RESERVATION_MINUTES * MINUTE > slot;

/** Inicios de las franjas que ocupa una visita que empieza en `start`. */
export const coveredSlots = (start: number): number[] =>
  Array.from(
    { length: Math.ceil(RESERVATION_MINUTES / SLOT_MINUTES) },
    (_, i) => start + i * SLOT_MINUTES * MINUTE,
  );
