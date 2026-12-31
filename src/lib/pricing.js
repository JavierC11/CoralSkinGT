// ==========================================
// CoralSkin GT - Precio de lanzamiento
// ==========================================
// El precio regular vive en products.price. El de lanzamiento solo aplica si
// es menor al regular y tiene una fecha de fin que aún no llega.

export function resolvePrice(row, now = Date.now()) {
  const regular = Number(row.price);
  const launch = Number(row.launch_price);
  const endsAt = Date.parse(row.launch_ends_at);

  if (launch > 0 && launch < regular && endsAt > now) {
    return { price: launch, regularPrice: regular, launchEndsAt: row.launch_ends_at };
  }
  return { price: regular, regularPrice: null, launchEndsAt: null };
}

/** Un carrito guardado vuelve al precio regular cuando termina el lanzamiento. */
export function expireLaunchPrice(item, now = Date.now()) {
  if (!item.regularPrice || Date.parse(item.launchEndsAt) > now) return item;
  return { ...item, price: item.regularPrice, regularPrice: null, launchEndsAt: null };
}

export function formatLaunchEnd(launchEndsAt) {
  return new Date(launchEndsAt).toLocaleDateString('es-GT', {
    day: 'numeric',
    month: 'long',
    timeZone: 'America/Guatemala',
  });
}
