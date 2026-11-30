module Main (main) where

import Blog.Helpers
import Data.Map.Strict qualified as Map
import Hakyll (defaultConfiguration, fromFilePath, inMemoryCache, previewPort, providerDirectory, toFilePath)
import Test.Tasty (TestTree, defaultMain, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

main :: IO ()
main = defaultMain tests

tests :: TestTree
tests =
  testGroup
    "Blog.Helpers"
    [ blogPageForPageNumberTests,
      buildAdjacentPostsMapTests,
      sortIdentifiersByDateTests,
      teaserFromBodyTests,
      hakyllConfigFromLookupTests
    ]

-- | Pagination routes: the first page is the top index.html,
-- later pages live in a numbered subdirectory.
blogPageForPageNumberTests :: TestTree
blogPageForPageNumberTests =
  testGroup
    "blogPageForPageNumber"
    [ testCase "first page is index.html" $ do
        -- Act:
        let route = toFilePath (blogPageForPageNumber 1)
        -- Assert:
        route @?= "index.html",
      testCase "later pages are in a subdirectory" $ do
        -- Act:
        let route = toFilePath (blogPageForPageNumber 3)
        -- Assert:
        route @?= "3/index.html"
    ]

-- | Adjacent-post maps: each post knows its older and newer neighbour.
buildAdjacentPostsMapTests :: TestTree
buildAdjacentPostsMapTests =
  testGroup
    "buildAdjacentPostsMap"
    [ testCase "links neighbours" $ do
        -- Assemble: three posts, oldest first.
        let posts = map fromFilePath ["a", "b", "c"]
            [oldest, middle, newest] = posts
        -- Act:
        let (prev, next) = buildAdjacentPostsMap posts
        -- Assert: prev points back, next points forward.
        (Map.toList prev, Map.toList next)
          @?= ([(middle, oldest), (newest, middle)], [(oldest, middle), (middle, newest)])
    ]

-- | Post sorting: newest first, by the date in the filename.
sortIdentifiersByDateTests :: TestTree
sortIdentifiersByDateTests =
  testGroup
    "sortIdentifiersByDate"
    [ testCase "newest first, by filename date" $ do
        -- Assemble: three posts in scrambled order.
        let scrambled =
              map
                fromFilePath
                [ "posts/x/2020-01-02-b.markdown",
                  "posts/2021-03-04-c.markdown",
                  "posts/y/2019-12-31-a.markdown"
                ]
        -- Act:
        let sorted = map toFilePath (sortIdentifiersByDate scrambled)
        -- Assert: newest first.
        sorted
          @?= [ "posts/2021-03-04-c.markdown",
                "posts/x/2020-01-02-b.markdown",
                "posts/y/2019-12-31-a.markdown"
              ]
    ]

-- | Teasers: markup stripped, cut at the more marker or at 60 words.
teaserFromBodyTests :: TestTree
teaserFromBodyTests =
  testGroup
    "teaserFromBody"
    [ testCase "stops at the more marker" $ do
        -- Assemble: a body with visible and hidden parts.
        let body = "<p>Hello <strong>there</strong></p><!-- more --><p>Hidden</p>"
        -- Act:
        let teaser = teaserFromBody body
        -- Assert: markup stripped, hidden part dropped.
        teaser @?= "Hello there",
      testCase "truncates to 60 words" $ do
        -- Assemble: a marker-free body of 100 words.
        let body = unwords (replicate 100 "word")
        -- Act:
        let teaser = teaserFromBody body
        -- Assert: exactly 60 words kept.
        length (words teaser) @?= 60
    ]

-- | Configuration comes from Hakyll's defaults, overridden by variables.
hakyllConfigFromLookupTests :: TestTree
hakyllConfigFromLookupTests =
  testGroup
    "hakyllConfigFromLookup"
    [ testCase "no variables gives the defaults" $ do
        -- Assemble: an empty environment.
        let config = hakyllConfigFromLookup (envFromList [])
        -- Assert: matches Hakyll's own defaults.
        providerDirectory config @?= providerDirectory defaultConfiguration
        inMemoryCache config @?= inMemoryCache defaultConfiguration,
      testCase "overrides from variables" $ do
        -- Assemble: provider dir, cache flag, and port are set.
        let env =
              envFromList
                [ ("HAKYLL_PROVIDER_DIRECTORY", "src-dir"),
                  ("HAKYLL_IN_MEMORY_CACHE", "false"),
                  ("HAKYLL_PREVIEW_PORT", "9000")
                ]
            config = hakyllConfigFromLookup env
        -- Assert: each override lands on its field.
        providerDirectory config @?= "src-dir"
        -- Existing behaviour, kept as-is: "false" yields True,
        -- contrary to the comment in hakyllConfigFromLookup.
        inMemoryCache config @?= True
        previewPort config @?= 9000
    ]

-- | Environment lookup backed by a fixed association list.
envFromList :: [(String, String)] -> (String -> Maybe String)
envFromList entries name = lookup name entries
