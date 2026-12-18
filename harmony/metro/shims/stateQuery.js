"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.ENVIRONMENT_REQUEST_INTERRUPTED = void 0;
exports.formatEnvironmentQueryError = formatEnvironmentQueryError;
exports.useEnvironmentQuery = useEnvironmentQuery;
const { useAtomRefresh, useAtomValue } = require("@effect/atom-react");
const Cause = require("effect/Cause");
const { AsyncResult, Atom } = require("effect/reactivity");
const { msg, useMessages } = require("gt-react-native");
const { m } = require("../../../apps/mobile/src/i18n/messages");

const EMPTY_ASYNC_RESULT_ATOM = Atom.make(AsyncResult.initial(false)).pipe(
  Atom.withLabel("mobile-environment-query:empty"),
);

const ENVIRONMENT_REQUEST_INTERRUPTED = msg("The connection dropped before this finished.");
exports.ENVIRONMENT_REQUEST_INTERRUPTED = ENVIRONMENT_REQUEST_INTERRUPTED;

function formatEnvironmentQueryError(cause, resolve = m) {
  if (Cause.hasInterruptsOnly(cause)) return resolve(ENVIRONMENT_REQUEST_INTERRUPTED);
  const error = Cause.squash(cause);
  const text = error instanceof Error && typeof error.message === "string" ? error.message.trim() : "";
  return text.length > 0 ? error.message : resolve(msg("The environment request failed."));
}

function useEnvironmentQuery(atom) {
  const selectedAtom = atom ?? EMPTY_ASYNC_RESULT_ATOM;
  const result = useAtomValue(selectedAtom);
  const refresh = useAtomRefresh(selectedAtom);
  const resolve = useMessages();
  return {
    data: AsyncResult.getOrElse(result, () => null),
    successResult: result._tag === "Success" && !result.waiting ? result : null,
    failure: result._tag === "Failure" ? Cause.squash(result.cause) : null,
    error: result._tag === "Failure" ? formatEnvironmentQueryError(result.cause, resolve) : null,
    isPending: atom !== null && result.waiting,
    isSuccess: result._tag === "Success",
    refresh,
  };
}
