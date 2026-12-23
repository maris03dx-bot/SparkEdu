
const {onCall, HttpsError} =
    require("firebase-functions/v2/https");

const {defineString} =
    require("firebase-functions/params");

const {getFirestore} =
    require("firebase-admin/firestore");

const {getAuth} =
    require("firebase-admin/auth");

const {createHash} = require("node:crypto");

const AUTH_API_KEY = defineString(
    "SPARKEDU_AUTH_API_KEY"
);

const ALLOWED_APPS = new Set([
  "1:500162403335:web:db8a5375dbc1d54e005ea2",
  "1:500162403335:android:f91e9d5330e2ad58005ea2",
]);

function invalidLogin() {
  return new HttpsError(
      "unauthenticated",
      "Invalid register number or password."
  );
}

// Basic persistent login rate limiting.
async function limitAttempts(db, identifier, limit) {
  const hash = createHash("sha256")
      .update(identifier)
      .digest("hex");

  const ref = db
      .collection("login_rate_limits")
      .doc(hash);

  const now = Date.now();
  const windowMs = 5 * 60 * 1000;

  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const data = snapshot.data() || {};

    const activeWindow =
        Number(data.expiresAtMs || 0) > now;

    const attempts = activeWindow
      ? Number(data.attempts || 0)
      : 0;

    if (attempts >= limit) {
      throw new HttpsError(
          "resource-exhausted",
          "Too many login attempts. Try again later."
      );
    }

    transaction.set(ref, {
      attempts: attempts + 1,
      expiresAtMs: activeWindow
        ? data.expiresAtMs
        : now + windowMs,
    });
  });
}

exports.resolveStudentLogin = onCall(
    {
      region: "asia-south1",
      enforceAppCheck: true,
      maxInstances: 3,
      timeoutSeconds: 30,
    },

    async (request) => {
      if (!request.app ||
          !ALLOWED_APPS.has(request.app.appId)) {
        throw new HttpsError(
            "permission-denied",
            "Unauthorized application."
        );
      }

      const registerNo =
          typeof request.data?.registerNo === "string"
            ? request.data.registerNo.trim()
            : "";

      const password =
          typeof request.data?.password === "string"
            ? request.data.password
            : "";

      // Student register numbers are numeric.
      if (!/^\d{1,32}$/.test(registerNo) ||
          !password ||
          password.length > 4096) {
        throw invalidLogin();
      }

      const db = getFirestore();

      try {
        const ip = request.rawRequest.ip;

        if (typeof ip === "string" && ip) {
          await limitAttempts(db, `ip:${ip}`, 30);
        }

        await limitAttempts(
            db,
            `student:${registerNo}`,
            5
        );

        const identifier = await db
            .collection("login_identifiers")
            .doc(registerNo)
            .get();

        const mapping = identifier.data();

        if (!mapping ||
            mapping.role !== "Student" ||
            typeof mapping.email !== "string" ||
            !mapping.email.trim()) {
          throw invalidLogin();
        }

        const email = mapping.email.trim();

        // Verify the existing Firebase password.
        const response = await fetch(
            "https://identitytoolkit.googleapis.com/v1/" +
            "accounts:signInWithPassword?key=" +
            encodeURIComponent(AUTH_API_KEY.value()),
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                email,
                password,
                returnSecureToken: true,
              }),
              signal: AbortSignal.timeout(15000),
            }
        );

        const result = await response.json();

        if (!response.ok ||
            !result.localId ||
            !result.idToken ||
            result.mfaPendingCredential) {
          throw invalidLogin();
        }

        // Verify that Firebase issued the token
        // for the correct project and account.
        const decoded = await getAuth()
            .verifyIdToken(result.idToken, true);

        if (decoded.uid !== result.localId) {
          throw invalidLogin();
        }

        // Verify the protected Student role.
        const profile = await db
            .collection("security_profiles")
            .doc(decoded.uid)
            .get();

        const securityData = profile.data();

        if (!securityData ||
            securityData.uid !== decoded.uid ||
            securityData.role !== "Student") {
          throw invalidLogin();
        }

        // Only return the account email after
        // successful password and role verification.
        return {
          success: true,
          email,
        };
      } catch (error) {
        if (error instanceof HttpsError) {
          throw error;
        }

        throw new HttpsError(
            "internal",
            "Login service unavailable. Please try again."
        );
      }
    }
);
