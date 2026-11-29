-- | Pure (or nearly pure) helpers used by the site generator.
module Blog.Helpers
  ( AdjPostMap,
    blogPageForPageNumber,
    buildAdjacentPostsMap,
    hakyllConfigFromLookup,
    hakyllEnvironmentVariables,
    sortIdentifiersByDate,
    teaserFromBody,
  )
where

import Data.List (findIndex, intercalate, isPrefixOf, sortBy, tails)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, isNothing)
import Data.Time.Clock (UTCTime)
import Data.Time.Format (defaultTimeLocale, parseTimeM)
import Hakyll
import System.FilePath (takeFileName)

blogPageForPageNumber :: Int -> Identifier
blogPageForPageNumber index = fromFilePath $ (if index == 1 then "" else show index ++ "/") ++ "index.html"

type AdjPostMap = Map.Map Identifier Identifier

buildAdjacentPostsMap :: [Identifier] -> (AdjPostMap, AdjPostMap)
buildAdjacentPostsMap posts =
  let buildMap :: [Identifier] -> [Identifier] -> AdjPostMap
      buildMap [] _ = Map.empty
      buildMap _ [] = Map.empty
      buildMap (k : ks) (v : vs) = Map.insert k v $ buildMap ks vs
   in (buildMap (tail posts) posts, buildMap posts (tail posts))

-- | Names of the environment variables read by 'hakyllConfigFromLookup'.
hakyllEnvironmentVariables :: [String]
hakyllEnvironmentVariables =
  [ "HAKYLL_DESTINATION_DIRECTORY",
    "HAKYLL_STORE_DIRECTORY",
    "HAKYLL_TMP_DIRECTORY",
    "HAKYLL_PROVIDER_DIRECTORY",
    "HAKYLL_DEPLOY_COMMAND",
    "HAKYLL_IN_MEMORY_CACHE",
    "HAKYLL_PREVIEW_HOST",
    "HAKYLL_PREVIEW_PORT"
  ]

-- | Hakyll configuration, overridden by the given environment lookup.
hakyllConfigFromLookup :: (String -> Maybe String) -> Configuration
hakyllConfigFromLookup env =
  defaultConfiguration
    { destinationDirectory = fromMaybe (destinationDirectory defaultConfiguration) maybeDestinationDirectory,
      storeDirectory = fromMaybe (storeDirectory defaultConfiguration) maybeStoreDirectory,
      tmpDirectory = fromMaybe (tmpDirectory defaultConfiguration) maybeTmpDirectory,
      providerDirectory = fromMaybe (providerDirectory defaultConfiguration) maybeProviderDirectory,
      deployCommand = fromMaybe (deployCommand defaultConfiguration) maybeDeployCommand,
      inMemoryCache = fromMaybe (inMemoryCache defaultConfiguration) maybeInMemoryCache,
      previewHost = fromMaybe (previewHost defaultConfiguration) maybePreviewHost,
      previewPort = fromMaybe (previewPort defaultConfiguration) maybePreviewPort
    }
  where
    maybeDestinationDirectory = env "HAKYLL_DESTINATION_DIRECTORY"
    maybeStoreDirectory = env "HAKYLL_STORE_DIRECTORY"
    maybeTmpDirectory = env "HAKYLL_TMP_DIRECTORY"
    maybeProviderDirectory = env "HAKYLL_PROVIDER_DIRECTORY"
    maybeDeployCommand = env "HAKYLL_DEPLOY_COMMAND"
    -- inMemoryCache = False only if the env variable is set to "false".
    maybeInMemoryCache = ("false" ==) <$> env "HAKYLL_IN_MEMORY_CACHE"
    maybePreviewHost = env "HAKYLL_PREVIEW_HOST"
    maybePreviewPort = read <$> env "HAKYLL_PREVIEW_PORT"

sortIdentifiersByDate :: [Identifier] -> [Identifier]
sortIdentifiersByDate identifiers =
  sortBy (flip byDate) identifiers
  where
    byDate id1 id2 =
      let fn1 = takeFileName $ toFilePath id1
          fn2 = takeFileName $ toFilePath id2
          parseTime' fn = parseTimeM True defaultTimeLocale "%Y-%m-%d" $ intercalate "-" $ take 3 $ splitAll "-" fn
       in compare (parseTime' fn1 :: Maybe UTCTime) (parseTime' fn2 :: Maybe UTCTime)

-- | Teaser of a post's HTML body: markup stripped, cut at @<!-- more -->@
--   or else at 60 words.
teaserFromBody :: String -> String
teaserFromBody = extractTeaser . maxLengthTeaser . compactTeaser
  where
    extractTeaser :: String -> String
    extractTeaser [] = []
    extractTeaser xs@(x : xr)
      | "<!-- more -->" `isPrefixOf` xs = []
      | otherwise = x : extractTeaser xr

    maxLengthTeaser :: String -> String
    maxLengthTeaser s =
      if isNothing (findIndex (isPrefixOf "<!-- more -->") (tails s))
        then unwords (take 60 (words s))
        else s

    compactTeaser :: String -> String
    compactTeaser =
      -- Composition of
      -- (replaceAll <PAT> (const ""))
      let toReplace =
            [ "<iframe [^>]*>",
              "<img [^>]*>",
              "<p>",
              "</p>",
              "<blockquote>",
              "</blockquote>",
              "<strong>",
              "</strong>",
              "<ol>",
              "</ol>",
              "<ul>",
              "</ul>",
              "<li>",
              "</li>",
              "<h[0-9][^>]*>",
              "</h[0-9]>",
              "<pre.*",
              "<a [^>]*>",
              "</a>"
            ]
       in foldr (\pat f -> (replaceAll pat (const "")) . f) id toReplace
