--------------------------------------------------------------------------------
{-# LANGUAGE OverloadedStrings #-}

import Control.Applicative (Alternative (..))
import Control.Monad ((>=>))
import Data.List (findIndex, intercalate, isPrefixOf, sortBy, tails)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, isNothing)
import Data.Time.Clock (UTCTime)
import Data.Time.Format (defaultTimeLocale, parseTimeM)
import GHC.IO.Encoding (setLocaleEncoding, utf8)
import Hakyll
import System.Environment (lookupEnv)
import System.FilePath (takeFileName)
import Text.Blaze.Html (toHtml, toValue, (!))
import Text.Blaze.Html.Renderer.String (renderHtml)
import Text.Blaze.Html5 qualified as H
import Text.Blaze.Html5.Attributes qualified as A
import Text.Pandoc qualified as PD
import Text.Pandoc.Highlighting (Style, breezeDark, pygments, styleToCss)

-- for tags, follow tutorial from:
-- http://javran.github.io/posts/2014-03-01-add-tags-to-your-hakyll-blog.html

-- Glob for matching the *.markdown posts under subdirectories of /posts/<category>/
postsGlob :: Pattern
postsGlob = "posts/**.markdown"

blogPageForPageNumber :: Int -> Identifier
blogPageForPageNumber index = fromFilePath $ (if index == 1 then "" else show index ++ "/") ++ "index.html"

-- | Public URL and Hakyll output prefix for this site.
--
-- `publicBlogBase` is https://rgoulter.com/blog with no trailing slash.
-- Hakyll joins that string to a root-absolute path (`/atom.xml`, `/posts/...`).
-- A trailing slash on the base produces `//` in the feed.
--
-- `outputRoutePrefix` is empty.
-- The build writes `posts/`, `images/`, `css/`, and `atom.xml` at the top of `_site/`.
-- The provider `just sync` recipe rsyncs `./_site/` into the host tree's `blog/` directory.
-- In-page links use Hakyll-site-root paths (`/posts/...`, `/images/...`, `/css/...`).
-- `relativizeUrls` turns those into relative links under the `/blog/` mount.
-- See README, "URL layout".
data SiteLayout = SiteLayout
  { publicBlogBase :: String,
    outputRoutePrefix :: String
  }

siteLayout :: SiteLayout
siteLayout =
  SiteLayout
    { publicBlogBase = "https://rgoulter.com/blog",
      outputRoutePrefix = ""
    }

--------------------------------------------------------------------------------
hakyllConfigFromEnvironment :: IO Configuration
hakyllConfigFromEnvironment = do
  maybeDestinationDirectory <- lookupEnv "HAKYLL_DESTINATION_DIRECTORY"
  maybeStoreDirectory <- lookupEnv "HAKYLL_STORE_DIRECTORY"
  maybeTmpDirectory <- lookupEnv "HAKYLL_TMP_DIRECTORY"
  maybeProviderDirectory <- lookupEnv "HAKYLL_PROVIDER_DIRECTORY"
  maybeDeployCommand <- lookupEnv "HAKYLL_DEPLOY_COMMAND"
  maybeInMemoryCacheStr <- lookupEnv "HAKYLL_IN_MEMORY_CACHE"
  maybePreviewHost <- lookupEnv "HAKYLL_PREVIEW_HOST"
  maybePreviewPortStr <- lookupEnv "HAKYLL_PREVIEW_PORT"
  -- inMemoryCache = False only if the env variable is set to "false".
  let maybeInMemoryCache = ("false" ==) <$> maybeInMemoryCacheStr
  let maybePreviewPort = read <$> maybePreviewPortStr
  return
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

--------------------------------------------------------------------------------
main :: IO ()
main = do
  setLocaleEncoding utf8
  hakyllConfig <- hakyllConfigFromEnvironment
  hakyllWith hakyllConfig $ do
    -- Routes use outputRoutePrefix from siteLayout. That prefix is empty:
    -- _site/ is unprefixed, and the /blog/ mount is applied by `just sync`.

    -----------------------------------------------------------------------------
    -- Static Content
    -- Copy the images, js, css, etc. to the output directory
    -----------------------------------------------------------------------------

    match "images/**" $ do
      route $ prefixOutputRoute idRoute
      compile copyFileCompiler

    match "js/**" $ do
      route $ prefixOutputRoute idRoute
      compile copyFileCompiler

    match "css/**" $ do
      route $ prefixOutputRoute idRoute
      compile compressCssCompiler

    -----------------------------------------------------------------------------
    -- Pandoc-compiled Output
    -----------------------------------------------------------------------------

    -- Take markdown from pages/*.markdown,
    -- delete the "pages/" part from route,
    -- so e.g. pages/foo.markdown -> foo.html
    match "pages/*" $ do
      route $ prefixOutputRoute $ gsubRoute "pages/" (const "") `composeRoutes` setExtension "html"
      compile $
        pandocCompiler'
          >>= loadAndApplyTemplate "templates/page-body.html" defaultContext
          >>= loadAndApplyTemplate "templates/default.html" defaultContext
          >>= relativizeUrls

    -- build up tags
    tags <- buildTags postsGlob (fromCapture "tags/*.html")

    categories <- buildCategories postsGlob (fromCapture "categories/*.html")

    allPosts <- getMatches postsGlob
    let sortedPosts = sortIdentifiersByDate allPosts
        -- build map of prev/next posts
        (prevPostMap, nextPostMap) = buildAdjacentPostsMap sortedPosts

    -- Each blogpost,
    --     to: posts/<category>/<date>-<title>.markdown
    --   from: posts/<category>/<date>-<title>.html
    --
    -- (category sometimes empty).
    match postsGlob $ do
      route $ prefixOutputRoute $ setExtension "html"
      compile $ do
        let postContext =
              field "nextPost" (lookupPostUrl nextPostMap)
                <> field "prevPost" (lookupPostUrl prevPostMap)
                <> postContextWithTags tags

        pandocCompiler'
          >>= saveSnapshot "postContent"
          >>= loadAndApplyTemplate "templates/post-body.html" postContext
          >>= loadAndApplyTemplate "templates/default.html" postContext
          >>= relativizeUrls

    -----------------------------------------------------------------------------
    -- Blog "support" pages
    --   (post pagination, tags, etc.)
    -----------------------------------------------------------------------------

    paginate <-
      buildPaginateWith
        ( sortRecentFirst
            >=> \identifiers -> return $ paginateEvery 10 identifiers
        )
        postsGlob
        blogPageForPageNumber

    -- Blog pagination:
    --   to: index.html, 2/index.html, 3/index.html, etc.
    paginateRules paginate $ \index itemsForPage -> do
      route $ prefixOutputRoute idRoute
      compile $ do
        let allContext =
              constField "title" "Blog"
                <> defaultContext

        makeItem ""
          >>= loadAndApplyTemplate "templates/paginated_previews-body.html" (paginatedPreviewsContext paginate index itemsForPage tags categories)
          >>= loadAndApplyTemplate "templates/default.html" allContext
          >>= relativizeUrls

    -- Blog tags:
    --   to: tags/<tag>.html
    tagsRules tags $ \tag postsPattern -> do
      route $ prefixOutputRoute idRoute
      postListRules ("Posts tagged \"" ++ tag ++ "\"") postsPattern

    -- Blog categories:
    --   to: categories/<category>.html
    tagsRules categories $ \tag postsPattern -> do
      route $ prefixOutputRoute idRoute
      postListRules ("Posts in category \"" ++ tag ++ "\"") postsPattern

    -- List of all blog posts in one page.
    create ["archive.html"] $ do
      route $ prefixOutputRoute idRoute
      postListRules "Archives" postsGlob

    -- Pandoc syntax highlighting. templates/default.html loads both sheets.
    create ["css/syntax-light.css"] $ do
      route $ prefixOutputRoute idRoute
      compile $ makeItem $ styleToCss pandocHighlightStyle

    create ["css/syntax-dark.css"] $ do
      route $ prefixOutputRoute idRoute
      compile $ makeItem $ styleToCss pandocDarkHighlightStyle

    -- Blog atom feed.
    create ["atom.xml"] $ do
      route $ prefixOutputRoute idRoute
      compile $ do
        -- Use the blogpost's body as its $description$ in the Atom feed.
        let feedItemContext = defaultContext <> bodyField "description"
        posts <-
          fmap (take 10) . recentFirst
            =<< loadAllSnapshots postsGlob "postContent"
        renderAtom feedConfiguration feedItemContext posts

    -- Register templates.
    match "templates/*" $ compile templateCompiler

--------------------------------------------------------------------------------

-- | Pandoc style for syntax-light.css. Code spans use this style.
pandocHighlightStyle :: Style
pandocHighlightStyle = pygments

-- | Pandoc style for syntax-dark.css (prefers-color-scheme: dark).
pandocDarkHighlightStyle :: Style
pandocDarkHighlightStyle = breezeDark

-- | Pandoc compiler settings.
pandocCompiler' :: Compiler (Item String)
pandocCompiler' =
  pandocCompilerWith
    defaultHakyllReaderOptions
    defaultHakyllWriterOptions
      { PD.writerHighlightStyle = Just pandocHighlightStyle
      }

--------------------------------------------------------------------------------

-- | Adds the given prefix to the route
prefixRouteWith :: String -> Routes
prefixRouteWith prefix =
  customRoute $ \id -> prefix ++ toFilePath id

-- | Apply `outputRoutePrefix` from `siteLayout`.
-- An empty prefix leaves the route unchanged, so `_site` stays unprefixed.
prefixOutputRoute :: Routes -> Routes
prefixOutputRoute routes =
  case outputRoutePrefix siteLayout of
    "" -> routes
    prefix -> prefixRouteWith prefix `composeRoutes` routes

--------------------------------------------------------------------------------

-- | RSS feed configuration.
feedConfiguration :: FeedConfiguration
feedConfiguration =
  FeedConfiguration
    { feedTitle = "Richard Goulter's Blog",
      feedDescription = "RSS feed for Richard Goulter's blog",
      feedAuthorName = "Richard Goulter",
      feedAuthorEmail = "richard.goulter+blog@gmail.com",
      feedRoot = publicBlogBase siteLayout
    }

--------------------------------------------------------------------------------

-- | A context (for the tag-body, archive-body templates) that contains
--
--     - A @$date$@ field (formatted <Month name> <day of month>, <year>)
--     - A @$body$@ field
--     - Metadata fields
--     - A @$url$@ 'urlField'
--     - A @$path$@ 'pathField'
--     - A @$title$@ 'titleField'
postListContext :: String -> Compiler [Item String] -> Context String
postListContext title posts =
  constField "title" title
    <> listField "posts" postListItemContext posts
    <> defaultContext
  where
    postListItemContext =
      dateField "date" "%B %e, %Y"
        <> defaultContext

-- | A context that contains
--
--     - A @$tags$@ 'tagsField'
--     - A @$date$@ field (formatted <Month name> <day of month>, <year>)
--     - A @$body$@ field
--     - Metadata fields
--     - A @$url$@ 'urlField'
--     - A @$path$@ 'pathField'
--     - A @$title$@ 'titleField'
postContextWithTags :: Tags -> Context String
postContextWithTags tags =
  tagsField "tags" tags
    <> dateField "date" "%B %e, %Y"
    <> defaultContext

-- | A context that contains
--
--     - A @$teaser$@ field
--     - A @$tags$@ 'tagsField'
--     - A @$date$@ field (formatted <Month name> <day of month>, <year>)
--     - A @$body$@ field
--     - Metadata fields
--     - A @$url$@ 'urlField'
--     - A @$path$@ 'pathField'
--     - A @$title$@ 'titleField'
teaserContext :: Tags -> Context String
teaserContext tags =
  field "teaser" teaserBody
    <> postContextWithTags tags

-- | A context that contains
--
--     - A @$posts$@ field, which is HTML which contains all the post previews
--     - A @$nextPageUrl$@ field, which is the URL of the older page.
--     - A @$previousPageUrl$@ field, which is the URL of the newer page.
--     - A @$taglist$@ field, which is HTML which contains the tag cloud.
--     - A @$categorylist$@ field, which is HTML which contains the list of categories.
paginatedPreviewsContext :: Paginate -> Int -> Pattern -> Tags -> Tags -> Context String
paginatedPreviewsContext paginate index itemsForPagePattern tags categories =
  field
    "posts"
    (const concatenatedPostTeaserBodies)
    <> tagCloudField "taglist" 80 200 tags
    <> tagListLinesField "categorylist" categories
    <> paginateContext paginate index
  where
    allSnapshots :: Compiler [Item String]
    allSnapshots = recentFirst =<< loadAllSnapshots itemsForPagePattern "postContent"
    itemBodyForTeaser :: Item String -> Compiler String
    itemBodyForTeaser item = itemBody <$> loadAndApplyTemplate "templates/teaser.html" (teaserContext tags) item
    concatenatedPostTeaserBodies :: Compiler String
    concatenatedPostTeaserBodies =
      allSnapshots
        >>= (fmap concat . mapM itemBodyForTeaser)

--------------------------------------------------------------------------------
postListRules :: String -> Pattern -> Rules ()
postListRules title postsPattern =
  compile $ do
    let context = postListContext title (recentFirst =<< loadAll postsPattern)

    makeItem ""
      >>= loadAndApplyTemplate "templates/post_list-body.html" context
      >>= loadAndApplyTemplate "templates/default.html" context
      >>= relativizeUrls

--------------------------------------------------------------------------------
type AdjPostMap = Map.Map Identifier Identifier

buildAdjacentPostsMap :: [Identifier] -> (AdjPostMap, AdjPostMap)
buildAdjacentPostsMap posts =
  let buildMap :: [Identifier] -> [Identifier] -> AdjPostMap
      buildMap [] _ = Map.empty
      buildMap _ [] = Map.empty
      buildMap (k : ks) (v : vs) = Map.insert k v $ buildMap ks vs
   in (buildMap (tail posts) posts, buildMap posts (tail posts))

lookupPostUrl :: AdjPostMap -> Item String -> Compiler String
lookupPostUrl postMap post =
  let ident = itemIdentifier post
      ident' = Map.lookup ident postMap
   in (fmap (maybe empty toUrl) . (maybe empty getRoute)) ident'

--------------------------------------------------------------------------------
teaserBody :: Item String -> Compiler String
teaserBody item = do
  let body = itemBody item
  return $ extractTeaser . maxLengthTeaser . compactTeaser $ body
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

--------------------------------------------------------------------------------
sortIdentifiersByDate :: [Identifier] -> [Identifier]
sortIdentifiersByDate identifiers =
  sortBy (flip byDate) identifiers
  where
    byDate id1 id2 =
      let fn1 = takeFileName $ toFilePath id1
          fn2 = takeFileName $ toFilePath id2
          parseTime' fn = parseTimeM True defaultTimeLocale "%Y-%m-%d" $ intercalate "-" $ take 3 $ splitAll "-" fn
       in compare (parseTime' fn1 :: Maybe UTCTime) (parseTime' fn2 :: Maybe UTCTime)

--------------------------------------------------------------------------------

-- | Render a simple tag list in HTML, with the tag count next to the item
renderTagListLines :: Tags -> Compiler String
renderTagListLines =
  renderTags makeLink (intercalate ",<br>")
  where
    makeLink tag url count _ _ =
      renderHtml $
        H.a ! A.href (toValue url) $
          toHtml (tag ++ " (" ++ show count ++ ")")

-- | Render a simple tag list in HTML, with the tag count next to the item
--   (<a> links, separated with ",<br>").
tagListLinesField :: String -> Tags -> Context String
tagListLinesField key tags =
  field key $ \_ -> renderTagListLines tags
