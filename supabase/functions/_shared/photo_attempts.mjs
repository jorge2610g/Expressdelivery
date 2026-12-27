// Lo que se le dice al conductor cuando su foto no cumple: motivo, intentos que quedan y espera.
const minutes = (n) => `${n} ${n === 1 ? 'minuto' : 'minutos'}`;

export function attemptMessage(reason, { left = null, wait_minutes: wait = 0 } = {}) {
  const tail = wait > 0 ? `Ya usaste tus 5 intentos. Vuelve a intentarlo en ${minutes(wait)}.`
    : left === 1 ? 'Te queda 1 intento.' : left > 1 ? `Te quedan ${left} intentos.` : '';
  return [reason, tail].filter(Boolean).join(' ');
}
