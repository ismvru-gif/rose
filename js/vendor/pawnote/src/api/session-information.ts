import { defaultFetcher, type Fetcher, type Request, setCookiesArrayToRequest, setHeaderToRequest } from "@literate.ink/utilities";
import { decodeSessionInformation } from "~/decoders/session-information";
import { encodeAccountKindToPath } from "~/encoders/account-kind";
import { BusyPageError, PageUnavailableError, SuspendedIPError, type AccountKind, type SessionInformation } from "~/models";
import { USER_AGENT } from "./private/user-agent";

const VERSION_FROM_HTML_REGEX = />PRONOTE (?<version>\d+\.\d+\.\d+)/;

export const sessionInformation = async (options: {
  base: string
  kind: AccountKind,
  params: Record<string, any>,
  cookies: string[]
}, fetcher: Fetcher = defaultFetcher) => {
  const url = new URL(options.base + "/" + encodeAccountKindToPath(options.kind));
  for (const [key, value] of Object.entries(options.params)) {
    url.searchParams.set(key, value);
  }

  const request: Request = { url, redirect: "manual" };
  setCookiesArrayToRequest(request, options.cookies);
  setHeaderToRequest(request, "User-Agent", USER_AGENT);

  const { content: html } = await fetcher(request);
  const version = html.match(VERSION_FROM_HTML_REGEX)?.groups?.version?.split(".").map(Number);
  if (!version) throw new PageUnavailableError();

  try {
    // Remove all spaces and line breaks.
    const body_cleaned = html.replace(/ /ug, "").replace(/\n/ug, "");

    // [Rose] Pronote 2026 : ce qui suit `Start({...})` varie selon les versions,
    // on cherche donc l'accolade fermante correspondante.
    const from = "Start({";
    const opening = body_cleaned.indexOf(from) + from.length - 1;
    if (opening < from.length - 1) throw new PageUnavailableError();
    let depth = 0, end = -1, quote = "";
    for (let i = opening; i < body_cleaned.length; i++) {
      const c = body_cleaned[i];
      if (quote) {
        if (c === "\\") i++;
        else if (c === quote) quote = "";
        continue;
      }
      if (c === "\"" || c === "'") quote = c;
      else if (c === "{") depth++;
      else if (c === "}" && --depth === 0) { end = i + 1; break; }
    }
    if (end === -1) throw new PageUnavailableError();
    const relaxed_data = body_cleaned.substring(opening, end);

    // Convert the relaxed JSON to something we can parse.
    const session_data_string = relaxed_data
      .replace(/(['"])?([a-z0-9A-Z_]+)(['"])?:/gu, "\"$2\": ")
      .replace(/'/gu, "\"");

    return {
      information: decodeSessionInformation(JSON.parse(session_data_string), options.base, version),
      version
    };
  }
  catch (error) {
    if (html.includes("Votre adresse IP est provisoirement suspendue")) {
      throw new SuspendedIPError();
    }
    else if (html.includes("Le site n'est pas disponible")) {
      throw new PageUnavailableError();
    }
    else if (html.includes("Le site est momentanément indisponible")) {
      throw new BusyPageError();
    }

    throw new PageUnavailableError();
  }
};
