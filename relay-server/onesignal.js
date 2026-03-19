const ONESIGNAL_API = "https://api.onesignal.com/notifications";

export async function sendOneSignalToExternalUsers({
  appId,
  restApiKey,
  externalUserIds,
  title,
  body,
  data = {},
}) {
  const ids = [
    ...new Set(
      (externalUserIds || []).filter(
        (x) => x && String(x).length > 0 && !String(x).startsWith("guest:")
      )
    ),
  ];
  if (ids.length === 0) return { skipped: true };

  const dataStrings = {};
  for (const [k, v] of Object.entries(data)) {
    dataStrings[k] = v == null ? "" : String(v);
  }

  const res = await fetch(ONESIGNAL_API, {
    method: "POST",
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      Authorization: `Key ${restApiKey}`,
    },
    body: JSON.stringify({
      app_id: appId,
      include_external_user_ids: ids,
      headings: { en: title, pt: title },
      contents: { en: body, pt: body },
      data: dataStrings,
    }),
  });

  const text = await res.text();
  if (!res.ok) {
    console.error("OneSignal", res.status, text);
    throw new Error(`OneSignal ${res.status}`);
  }
  return JSON.parse(text || "{}");
}
