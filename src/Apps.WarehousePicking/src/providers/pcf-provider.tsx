import { useMemo } from "react"
import { CodeAppProvider } from "@talxis/base-controls"
import { openRecordPage, warehouseDataSources } from "@/utils/Entities"

type PcfProviderProps = {
  children: React.ReactNode
  /** The current Fluent v9 theme, so controls follow light/dark mode with the rest of the app. */
  fluentDesignLanguage: Pick<ComponentFramework.FluentDesignState, "isDarkTheme" | "tokenTheme">
}

// Runs TALXIS base controls in this code app: CodeAppProvider gives them a PCF context over the
// warehouse tables' generated services and schemas (utils/Entities.ts), and opens records on the
// app's own pages. A record without a page (e.g. a location in a lookup) stays where it is.
export function PcfProvider({ children, fluentDesignLanguage }: PcfProviderProps) {
  const baseContext = useMemo(
    () => ({ fluentDesignLanguage }) as unknown as ComponentFramework.Context<unknown>,
    [fluentDesignLanguage]
  )

  return (
    <CodeAppProvider
      dataSources={warehouseDataSources}
      context={baseContext}
      onOpenForm={({ entityName, entityId }) => openRecordPage(entityName, entityId)}
    >
      {children}
    </CodeAppProvider>
  )
}
