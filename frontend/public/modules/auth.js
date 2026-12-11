import Keycloak from "../vendor/keycloak.js";

export const keycloakConfig = {
  url: "https://bscit.sit.kmutt.ac.th/intproj26/keycloak/",
  realm: "itb-csv",
  clientId: "ip26-pulse",
};

const keycloak = new Keycloak(keycloakConfig);

export async function requireSignIn() {
  await keycloak.init({
    onLoad: "login-required",
    pkceMethod: "S256",
    checkLoginIframe: false,
  });

  const t = keycloak.tokenParsed;
  return {
    username: t.preferred_username,
    name: t.name,
    roles: t.realm_access?.roles ?? [],
  };
}

export function signOut(redirectUri = new URL("./", location.href).href) {
  return keycloak.logout({ redirectUri });
}

export async function getValidToken() {
  try {
    await keycloak.updateToken(30);
  } catch (err) {
    keycloak.login({ redirectUri: window.location.href });
    const sessionErr = new Error("Session ended, redirecting to login");
    sessionErr.isSessionRedirect = true;
    throw sessionErr;
  }
  return keycloak.token;
}
