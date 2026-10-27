module Access exposing (ReadAccess, WriteAccess, user, verify, verifyReadKey, verifyWriteKey, writeCurrent, writeHash)

import Crypto.Hash
import Domain exposing (User(..))
import Env
import Types exposing (Session)


type ReadAccess
    = DotReadAccess


type WriteAccess
    = DotWriteAccess String


verifyReadKey : String -> Maybe ReadAccess
verifyReadKey key =
    -- An empty configuration denies access without sharing browser credentials.
    if
        String.length Env.apiReadKeyHash
            == 64
            && String.length key
            == 43
            && String.all keyChar key
            && Crypto.Hash.sha256 key
            == Env.apiReadKeyHash
    then
        Just DotReadAccess

    else
        verifyWriteKey key |> Maybe.map (\_ -> DotReadAccess)


verifyWriteKey : String -> Maybe WriteAccess
verifyWriteKey key =
    if String.length key == 43 && String.all keyChar key then
        let
            hash =
                Crypto.Hash.sha256 key
        in
        if writeCurrent hash then
            Just (DotWriteAccess hash)

        else
            Nothing

    else
        Nothing


writeHash : WriteAccess -> String
writeHash (DotWriteAccess hash) =
    hash


writeCurrent : String -> Bool
writeCurrent hash =
    -- Recheck both revocation and credential separation before queued writes run.
    String.length hash
        == 64
        && hash
        == Env.apiWriteKeyHash
        && hash
        /= Env.apiReadKeyHash
        && hash
        /= Env.userOneKeyHash
        && hash
        /= Env.userTwoKeyHash


verify : String -> String -> Maybe Session
verify username key =
    let
        account =
            case String.toLower (String.trim username) of
                "rolo" ->
                    Just UserOne

                "dot" ->
                    Just UserTwo

                _ ->
                    Nothing
    in
    -- Keys contain 32 random bytes encoded as base64url, not chosen passwords.
    if String.length key == 43 && String.all keyChar key then
        account
            |> Maybe.andThen
                (\candidate ->
                    let
                        expected =
                            keyHash candidate
                    in
                    if String.length expected == 64 && Crypto.Hash.sha256 key == expected then
                        Just { user = candidate, keyHash = expected }

                    else
                        Nothing
                )

    else
        Nothing


user : Session -> Maybe User
user session =
    -- Replacing a key also revokes sessions created with the previous key.
    if String.length session.keyHash == 64 && session.keyHash == keyHash session.user then
        Just session.user

    else
        Nothing


keyHash : User -> String
keyHash account =
    case account of
        UserOne ->
            Env.userOneKeyHash

        UserTwo ->
            Env.userTwoKeyHash


keyChar : Char -> Bool
keyChar char =
    Char.isAlphaNum char || char == '-' || char == '_'
