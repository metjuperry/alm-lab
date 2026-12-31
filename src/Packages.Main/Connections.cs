using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Reflection;
using System.Text;
using System.Threading.Tasks;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Organization;
using Microsoft.Xrm.Tooling.Connector;
using Newtonsoft.Json.Linq;

namespace Packages.Main
{
    /// <summary>
    /// Creates the connections that the deployment settings name, where the environment doesn't have them.
    /// We pick each connection's id, not Power Platform, so the next deployment finds the same connection
    /// instead of adding one. Whoever deploys owns the connections it creates, and may use them.
    ///
    /// Only for connections that need no person: a connector without a sign-in, and Microsoft Dataverse
    /// signed in as an app. That takes AZURE_CLIENT_ID, AZURE_TENANT_ID and DATAVERSE_CLIENT_SECRET in the
    /// environment variables of the deploying process.
    /// </summary>
    internal static class Connections
    {
        private const string PowerApps = "https://service.powerapps.com/";
        private const string DataverseConnector = "shared_commondataserviceforapps";

        public static void CreateMissing(CrmServiceClient client, IEnumerable<JObject> references, Action<string> log)
        {
            var token = GetPowerAppsToken(client);
            if (token == null)
            {
                log("This deployment tool gives packages no sign-in for Power Apps: the connections have to be there already.");
                return;
            }

            var organization = (RetrieveCurrentOrganizationResponse)client.Execute(
                new RetrieveCurrentOrganizationRequest { AccessType = EndpointAccessType.Default });
            using (var http = new HttpClient())
            {
                http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);
                foreach (var reference in references)
                {
                    CreateIfMissing(http, organization.Detail.EnvironmentId, reference, log);
                }
            }
        }

        private static void CreateIfMissing(HttpClient http, string environmentId, JObject reference, Action<string> log)
        {
            var name = (string)reference["LogicalName"];
            var id = (string)reference["ConnectionId"];
            var connector = ((string)reference["ConnectorId"]).Split('/').Last();
            var url = $"https://api.powerapps.com/providers/Microsoft.PowerApps/apis/{connector}/connections/{Uri.EscapeDataString(id)}"
                + $"?api-version=2020-06-01&$filter=environment%20eq%20'{environmentId}'";

            var connection = Send(http, HttpMethod.Get, url, null);
            var exists = connection != null;

            // With a secret at hand, write the Dataverse connection again, so a renewed secret takes effect.
            var isDataverse = connector == DataverseConnector;
            var renew = exists && isDataverse && HasValue("DATAVERSE_CLIENT_SECRET");
            if (!exists || renew)
            {
                connection = Send(http, HttpMethod.Put, url, new JObject
                {
                    ["properties"] = new JObject
                    {
                        ["displayName"] = $"{name} (package)",
                        ["environment"] = new JObject
                        {
                            ["id"] = $"/providers/Microsoft.PowerApps/environments/{environmentId}",
                            ["name"] = environmentId
                        },
                        ["connectionParameters"] = isDataverse ? AppSignIn(name) : new JObject()
                    }
                });
            }

            var problem = connection.SelectTokens("properties.statuses[*]").FirstOrDefault(s => (string)s["status"] != "Connected");
            if (problem != null)
            {
                throw new InvalidOperationException($"The connection {id} for {name} is not connected: "
                    + $"{(string)problem.SelectToken("error.message") ?? (string)problem["status"]}. "
                    + "A package can't create a connection that needs a person to sign in.");
            }
            log($"{name}: {(renew ? "updated the connection" : exists ? "found the connection" : "created the connection")} {id}.");
        }

        private static JObject AppSignIn(string name)
        {
            var missing = new[] { "AZURE_CLIENT_ID", "AZURE_TENANT_ID", "DATAVERSE_CLIENT_SECRET" }.Where(v => !HasValue(v)).ToList();
            if (missing.Count > 0)
            {
                throw new InvalidOperationException($"{name} has no connection yet, and creating one takes {string.Join(", ", missing)}.");
            }
            return new JObject
            {
                ["token:TenantId"] = Environment.GetEnvironmentVariable("AZURE_TENANT_ID"),
                ["token:clientId"] = Environment.GetEnvironmentVariable("AZURE_CLIENT_ID"),
                ["token:clientSecret"] = Environment.GetEnvironmentVariable("DATAVERSE_CLIENT_SECRET"),
                ["token:grantType"] = "client_credentials"
            };
        }

        private static bool HasValue(string variable) => !string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable(variable));

        /// <summary>Sends a request and returns the answer, or null when a GET finds nothing.</summary>
        private static JObject Send(HttpClient http, HttpMethod method, string url, JObject body)
        {
            using (var request = new HttpRequestMessage(method, url))
            {
                if (body != null) { request.Content = new StringContent(body.ToString(), Encoding.UTF8, "application/json"); }
                using (var response = Wait(() => http.SendAsync(request)))
                {
                    if (method == HttpMethod.Get && response.StatusCode == HttpStatusCode.NotFound) { return null; }
                    var content = Wait(() => response.Content.ReadAsStringAsync());
                    if (!response.IsSuccessStatusCode)
                    {
                        // The answer names the problem. The request, which can hold a secret, stays out of the log.
                        throw new InvalidOperationException($"Power Apps answered {(int)response.StatusCode} to {method} {url}: {content}");
                    }
                    return JObject.Parse(content);
                }
            }
        }

        /// <summary>
        /// A token for Power Apps from the sign-in that this deployment runs with, or null when the tool
        /// offers none. txc's client can get a token for any service, but the property that does it isn't
        /// public, so this needs reflection and a check when txc is updated.
        /// </summary>
        private static string GetPowerAppsToken(CrmServiceClient client)
        {
            var provider = client.GetType()
                .GetProperty("GetAccessToken", BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic)
                ?.GetValue(client) as Func<string, Task<string>>;
            return provider == null ? null : Wait(() => provider(PowerApps));
        }

        private static T Wait<T>(Func<Task<T>> start) => Task.Run(start).GetAwaiter().GetResult();
    }
}

