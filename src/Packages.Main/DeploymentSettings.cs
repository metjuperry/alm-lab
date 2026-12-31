using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace Packages.Main
{
    /// <summary>
    /// The connections and environment variable values of one environment, read from
    /// DeploymentSettings/&lt;environment&gt;/&lt;solution unique name&gt;.json in the package. Each file is
    /// a standard deployment settings file, as 'pac solution create-settings' writes it.
    /// </summary>
    internal sealed class DeploymentSettings
    {
        private const string FolderName = "DeploymentSettings";

        // A value like ${TEAMS_WEBHOOK_URL} is not in the package: whoever deploys passes it in an
        // environment variable of the deploying process, such as a pipeline secret.
        private static readonly Regex PassedIn = new Regex(@"^\$\{(\w+)\}$");

        private readonly Dictionary<string, JObject> _bySolution =
            new Dictionary<string, JObject>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<Guid, string> _activeFlows = new Dictionary<Guid, string>();

        public IEnumerable<string> Solutions => _bySolution.Keys;

        /// <summary>Id and name of the flows that these solutions ship turned on.</summary>
        public IEnumerable<KeyValuePair<Guid, string>> ActiveFlows => _activeFlows;

        public IEnumerable<JObject> ConnectionReferences =>
            _bySolution.Values.SelectMany(s => Items(s, "ConnectionReferences"));

        public bool Covers(string solutionName) => _bySolution.ContainsKey(solutionName);

        /// <summary>
        /// Reads and checks an environment's files. Throws when the environment is unknown or a value
        /// is missing, so a deployment stops before the first solution is imported.
        /// </summary>
        public static DeploymentSettings Load(string assetsFolder, string environment)
        {
            var folder = Path.Combine(assetsFolder, FolderName, environment);
            var files = Directory.Exists(folder) ? Directory.GetFiles(folder, "*.json") : new string[0];
            if (files.Length == 0)
            {
                throw new InvalidOperationException($"This package has no deployment settings for the environment '{environment}'.");
            }

            var settings = new DeploymentSettings();
            var missing = new List<string>();
            foreach (var file in files)
            {
                var solution = Path.GetFileNameWithoutExtension(file);
                var content = ParseJson(File.ReadAllText(file));
                missing.AddRange(FindMissing(content, "ConnectionReferences", "LogicalName", "ConnectionId", "ConnectorId")
                    .Concat(FindMissing(content, "EnvironmentVariables", "SchemaName", "Value"))
                    .Select(value => $"{environment}/{Path.GetFileName(file)}: {value}"));
                settings._bySolution[solution] = content;
            }

            if (missing.Count > 0)
            {
                throw new InvalidOperationException("Deployment settings are not filled in: " + string.Join("; ", missing));
            }
            return settings;
        }

        /// <summary>
        /// Fills in the values that are passed in while deploying. One that isn't passed in is left out,
        /// so the environment keeps the value it has.
        /// </summary>
        public void FillInPassedValues(Action<string> log)
        {
            foreach (var variable in _bySolution.Values.SelectMany(s => Items(s, "EnvironmentVariables")).ToList())
            {
                var match = PassedIn.Match((string)variable["Value"]);
                if (!match.Success) { continue; }

                var value = Environment.GetEnvironmentVariable(match.Groups[1].Value);
                if (string.IsNullOrWhiteSpace(value))
                {
                    log($"{match.Groups[1].Value} is not set: {variable["SchemaName"]} is left as it is.");
                    variable.Remove();
                }
                else
                {
                    variable["Value"] = value;
                }
            }
        }

        /// <summary>
        /// Replaces the name of a custom connector with the id it has in this environment, like
        /// shared_lab-5fopen-20food-20facts-5f7e99... Built-in connectors have the same id everywhere.
        /// </summary>
        /// <param name="findId">Gives the id of a connector by its name, null when it isn't there.</param>
        public void ResolveConnectorIds(Func<string, string> findId)
        {
            foreach (var reference in ConnectionReferences)
            {
                var path = ((string)reference["ConnectorId"]).Split('/');
                var name = path.Last();
                if (name.StartsWith("shared_", StringComparison.OrdinalIgnoreCase)) { continue; }

                path[path.Length - 1] = findId(name)
                    ?? throw new InvalidOperationException($"The custom connector {name} is not in this environment. Import the solution that has it first.");
                reference["ConnectorId"] = string.Join("/", path);
            }
        }

        /// <summary>
        /// Hands the values to Package Deployer, which reads &lt;solution&gt;_DeploymentSettings right before
        /// it imports that solution and passes them along with the import.
        /// </summary>
        public void AddTo(IDictionary<string, object> runtimeSettings)
        {
            foreach (var solution in _bySolution)
            {
                runtimeSettings[solution.Key + "_DeploymentSettings"] =
                    Convert.ToBase64String(Encoding.UTF8.GetBytes(solution.Value.ToString()));
            }
        }

        /// <summary>
        /// Points the flows in the package at this environment's connectors and notes which flows should
        /// be on. A custom connector has a different id in every environment. Dataverse resolves it in the
        /// connection reference, but not in the flow definition, and a flow that names an unknown
        /// connector can't be turned on.
        /// </summary>
        public void PrepareFlows(string assetsFolder)
        {
            var found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var path in Directory.GetFiles(assetsFolder, "*.zip"))
            {
                var solution = GetSolutionName(path);
                if (solution == null || !_bySolution.TryGetValue(solution, out var settings)) { continue; }
                found.Add(solution);

                using (var zip = ZipFile.Open(path, ZipArchiveMode.Update))
                {
                    var connectorIds = Items(settings, "ConnectionReferences").ToDictionary(
                        r => (string)r["LogicalName"], r => (string)r["ConnectorId"], StringComparer.OrdinalIgnoreCase);
                    foreach (var entry in zip.Entries.Where(IsFlow).ToList())
                    {
                        var flow = ParseJson(Read(entry));
                        if (ResolveConnectors(flow, connectorIds)) { Replace(zip, entry, flow.ToString()); }
                    }
                    AddActiveFlows(XDocument.Parse(Read(zip.GetEntry("customizations.xml"))));
                }
            }

            var unknown = _bySolution.Keys.Where(name => !found.Contains(name)).ToList();
            if (unknown.Count > 0)
            {
                throw new InvalidOperationException("Deployment settings name solutions that are not in this package: " + string.Join(", ", unknown));
            }
        }

        private void AddActiveFlows(XDocument customizations)
        {
            const string cloudFlow = "5";
            const string activated = "1";
            foreach (var workflow in customizations.Descendants("Workflow")
                .Where(w => (string)w.Element("Category") == cloudFlow && (string)w.Element("StateCode") == activated))
            {
                _activeFlows[Guid.Parse((string)workflow.Attribute("WorkflowId"))] = (string)workflow.Attribute("Name");
            }
        }

        private static bool ResolveConnectors(JObject flow, IDictionary<string, string> connectorIds)
        {
            var changed = false;
            var references = flow.SelectToken("properties.connectionReferences") as JObject;
            foreach (var reference in references?.Properties() ?? Enumerable.Empty<JProperty>())
            {
                var logicalName = (string)reference.Value.SelectToken("connection.connectionReferenceLogicalName");
                if (logicalName == null || !connectorIds.TryGetValue(logicalName, out var connectorId)) { continue; }

                if (reference.Value["api"] is JObject api) { changed |= Set(api, "name", connectorId.Split('/').Last()); }

                // Every trigger and action names its connection by the reference's key.
                foreach (var host in flow.SelectTokens("properties.definition..host").OfType<JObject>()
                    .Where(h => (string)h["connectionName"] == reference.Name))
                {
                    changed |= Set(host, "apiId", connectorId);
                }
            }
            return changed;
        }

        private static bool Set(JObject target, string property, string value)
        {
            if ((string)target[property] == value) { return false; }
            target[property] = value;
            return true;
        }

        private static IEnumerable<string> FindMissing(JObject settings, string list, string name, params string[] values)
        {
            return Items(settings, list).SelectMany(item => new[] { name }.Concat(values)
                .Where(property => string.IsNullOrWhiteSpace((string)item[property]))
                .Select(property => $"{(string)item[name] ?? list} has no {property}"));
        }

        private static IEnumerable<JObject> Items(JObject settings, string list)
        {
            return (settings[list] as JArray)?.OfType<JObject>() ?? Enumerable.Empty<JObject>();
        }

        // Null for a zip that is not a solution, such as the reference data package.
        private static string GetSolutionName(string path)
        {
            using (var zip = ZipFile.OpenRead(path))
            {
                var manifest = zip.GetEntry("solution.xml");
                return manifest == null ? null : XDocument.Parse(Read(manifest)).Descendants("UniqueName").First().Value;
            }
        }

        private static bool IsFlow(ZipArchiveEntry entry)
        {
            return entry.FullName.StartsWith("Workflows/", StringComparison.OrdinalIgnoreCase)
                && entry.FullName.EndsWith(".json", StringComparison.OrdinalIgnoreCase);
        }

        private static string Read(ZipArchiveEntry entry)
        {
            using (var reader = new StreamReader(entry.Open())) { return reader.ReadToEnd(); }
        }

        private static void Replace(ZipArchive zip, ZipArchiveEntry entry, string content)
        {
            var name = entry.FullName;
            entry.Delete();
            using (var writer = new StreamWriter(zip.CreateEntry(name).Open())) { writer.Write(content); }
        }

        // Newtonsoft turns text that looks like a date into a date by default, which would rewrite it.
        private static JObject ParseJson(string json)
        {
            using (var reader = new JsonTextReader(new StringReader(json)) { DateParseHandling = DateParseHandling.None })
            {
                return JObject.Load(reader);
            }
        }
    }
}

