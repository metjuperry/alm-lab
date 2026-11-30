import type { ICodeAppDataSource } from "@talxis/client-libraries";
import { Lab_warehouseitemsService } from "@/generated/services/Lab_warehouseitemsService";
import { Lab_warehouselocationsService } from "@/generated/services/Lab_warehouselocationsService";
import { Lab_warehousetransactionsService } from "@/generated/services/Lab_warehousetransactionsService";
import { Lab_productsService } from "@/generated/services/Lab_productsService";
import warehouseItemsSchema from "../../.power/schemas/dataverse/warehouseitems.Schema.json";
import warehouseLocationsSchema from "../../.power/schemas/dataverse/warehouselocations.Schema.json";
import warehouseTransactionsSchema from "../../.power/schemas/dataverse/warehousetransactions.Schema.json";
import productsSchema from "../../.power/schemas/dataverse/products.Schema.json";

// The warehouse tables as TALXIS base controls work with them (handed to CodeAppProvider in
// pcf-provider.tsx): each table's generated service and its schema. Grids, forms and lookups read and
// write through the services; columns, labels, choices and lookup targets come from the schemas.
export const warehouseDataSources: ICodeAppDataSource[] = [
  { service: Lab_warehouseitemsService, schema: warehouseItemsSchema },
  { service: Lab_warehouselocationsService, schema: warehouseLocationsSchema },
  { service: Lab_warehousetransactionsService, schema: warehouseTransactionsSchema },
  { service: Lab_productsService, schema: productsSchema },
];

// The app's page for one record, by table: opening a record (a grid link, a phone card) goes there.
// Tables without one show no links.
const recordPages: Record<string, (id: string) => string> = {
  lab_warehouseitem: (id) => `/items/${id}`,
};

let navigate: ((path: string) => void) | undefined;

/** Called by the router, so opening a record navigates in-app instead of reloading the page. */
export function setHostNavigate(fn: (path: string) => void) {
  navigate = fn;
}

/** Opens a record on its page; a record without one (e.g. a location in a lookup) stays where it is. */
export function openRecordPage(entityName: string | undefined, id: string | undefined) {
  const path = entityName && id ? recordPages[entityName]?.(id) : undefined;
  if (path && navigate) navigate(path);
}

export function hasRecordPage(entityName: string): boolean {
  return entityName in recordPages;
}
