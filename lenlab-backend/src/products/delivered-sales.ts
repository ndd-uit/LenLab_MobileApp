// Keep the order join server-side. Only expose the sum, never individual orders.
export const salesProjection = 'sales:order_items(quantity,orders!inner())';
export const deliveredStatuses = ['delivered', 'completed'];
export function deliveredCount(sales: {quantity:number}[] | undefined): number {
  return (sales ?? []).reduce((sum, line) => sum + Number(line.quantity), 0);
}
