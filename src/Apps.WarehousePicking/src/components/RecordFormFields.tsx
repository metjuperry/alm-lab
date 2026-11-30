import { Form } from "@talxis/base-controls";
import type { IColumn } from "@talxis/client-libraries";
import { RequiredLevelEnum } from "@talxis/client-metadata";

export type FormField = {
  /** The column's logical name; its type, label, choices and lookup targets come from the schema. */
  name: string;
  /** A label other than the column's display name. */
  label?: string;
  /** Rules on top of the schema's, e.g. { MinValue: 1 } for a quantity. */
  metadata?: IColumn["metadata"];
  required?: boolean;
  /** Shown but not editable. */
  disabled?: boolean;
  /** data-testid of the field's wrapper; defaults to "field-<column name without publisher prefix>". */
  testId?: string;
};

type RecordFormFieldsProps = {
  /** Every field, in order; must sit inside a RecordForm. */
  fields: FormField[];
  /** How many columns the fields are spread over (in order, top to bottom per column); 1 by default.
   *  The columns wrap at narrower widths: two on medium, one on small. */
  columnCount?: number;
  /** A title bar on the fields' section; none by default. */
  sectionLabel?: string;
};

// The labelled fields of a RecordForm: one Form.Field/Cell/Control per field, with a * on the
// required ones and a test id on each field's wrapper. Form.Control picks the control from the
// column's type, lookups included: they search their table through CodeAppProvider.
export function RecordFormFields({ fields, columnCount = 1, sectionLabel }: RecordFormFieldsProps) {
  const perColumn = Math.ceil(fields.length / columnCount);
  const groups = Array.from({ length: columnCount }, (_, index) => fields.slice(index * perColumn, (index + 1) * perColumn));
  // Form.Section places its Form.Columns side by side, this many per row at each width
  const layout = { lg: columnCount, md: Math.min(columnCount, 2), sm: 1, xs: 1 };

  return (
    <Form.Section label={sectionLabel} showLabel={!!sectionLabel} showBar={!!sectionLabel} layout={layout}>
      {groups.map((group, index) => (
        <Form.Column key={index}>
          {group.map(({ name, required, disabled, testId }) => {
            const level = required ? RequiredLevelEnum.ApplicationRequired : RequiredLevelEnum.None;
            return (
              <Form.Field key={name} name={name} requiredLevel={level}>
                {/* Explicit on the cell too, so the * shows before the first submit */}
                <Form.Cell requiredLevel={level}>
                  <div data-testid={testId ?? `field-${name.replace(/^[^_]+_/, "")}`}>
                    <Form.Control disabled={disabled} />
                  </div>
                </Form.Cell>
              </Form.Field>
            );
          })}
        </Form.Column>
      ))}
    </Form.Section>
  );
}
