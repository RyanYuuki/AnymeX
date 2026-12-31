const detailsPrimaryQuery = '''
    query (\$id: Int) {
      Media(id: \$id) {
        id
        idMal
        isAdult
        title {
          userPreferred
          romaji
          english
          native
        }
        synonyms
        description
        coverImage {
          color
          large   
        }
        bannerImage
        type
        averageScore
        episodes
        type
        season
        seasonYear
        duration
        status
        chapters
        format
        popularity
        countryOfOrigin
        source
        startDate {
          year
          month
          day
        }
        endDate {
          year
          month
          day
        }
        genres
        tags {
          name
          rank
          isMediaSpoiler
          isGeneralSpoiler
        }
        studios {
          nodes {
            id
            name
          }
        }
        characters(sort: [ROLE, FAVOURITES_DESC], perPage: 25, page: 1) {
          edges {
            role
            node {
              id
              name {
                full
              }
              favourites
              image {
                large
              }
            }
            voiceActors(language: JAPANESE) {
              id
              languageV2
              name {
                full
              }
              image {
                large
              }
            }
          }
        }
        nextAiringEpisode {
          airingAt
          timeUntilAiring
          episode
        }
        rankings {
          rank
          type
          year
          allTime
          context
        }
      }
    }
  ''';

const detailsSecondaryQuery = '''
    query (\$id: Int) {
      Media(id: \$id) {
        id
        favourites
        staffPreview: staff(perPage: 25, sort: [RELEVANCE, ID]) {
          edges {
            role
            node {
              id
              name {
                full
                userPreferred
              }
              image {
                large
              }
            }
          }
        }
        externalLinks {
          url
          site
        }
        trailer {
          id
          site
          thumbnail
        }
        relations {
          edges {
            relationType
            node {
              id
              title {
                userPreferred
                romaji
                english
              }
              coverImage {
                large
                color
              }
              bannerImage
              type
              status
              averageScore
            }
          }
        }
        recommendations {
          edges {
            node {
              mediaRecommendation {
                id
                title {
                  userPreferred
                  romaji
                  english
                }
                coverImage {
                  large
                  color
                }
                type
                averageScore
              }
            }
          }
        }
      }
      Page(page: 1) {
        mediaList(isFollowing: true, sort: [STATUS], mediaId: \$id) {
          id
          status
          score(format: POINT_100)
          progress
          user {
            id
            name
            avatar {
              large
            }
          }
        }
      }
    }
  ''';

const characterDetailsQuery = '''
  query(\$id: Int) {
    Character(id: \$id) {
      id
      name {
        full
        native
        userPreferred
      }
      image {
        large
      }
      description
      gender
      age
      bloodType
      dateOfBirth {
        year
        month
        day
      }
      favourites
      isFavourite
      media(sort: POPULARITY_DESC, perPage: 25) {
        edges {
          node {
            id
            title {
          userPreferred
              english
              romaji
              native
            }
            coverImage {
              large
              color
            }
            type
            format
            averageScore
            seasonYear
            startDate {
              year
            }
            mediaListEntry {
              status
            }
          }
          characterRole
          voiceActors(sort: [RELEVANCE, ID]) {
            id
            name {
              full
              userPreferred
            }
            image {
              large
            }
            languageV2
          }
        }
      }
    }
  }
''';

const staffDetailsQuery = '''
  query(\$id: Int, \$characterPage: Int = 1, \$staffPage: Int = 1) {
    Staff(id: \$id) {
      id
      name {
        full
        native
        userPreferred
      }
      image {
        large
      }
      description
      gender
      age
      dateOfBirth {
        year
        month
        day
      }
      yearsActive
      homeTown
      favourites
      isFavourite
      bloodType
      characters(sort: FAVOURITES_DESC, perPage: 50, page: \$characterPage) {
        pageInfo {
          hasNextPage
          lastPage
        }
        edges {
          node {
            id
            name {
              full
              userPreferred
            }
            image {
              large
            }
            media(sort: POPULARITY_DESC, perPage: 1) {
               nodes {
                 id
                 title {
          userPreferred
                   english
                   romaji
                   native
                 }
               }
            }
          }
          role
        }
      }
      staffMedia(sort: POPULARITY_DESC, perPage: 50, page: \$staffPage) {
        pageInfo {
          hasNextPage
          lastPage
        }
        edges {
          node {
            id
            title {
          userPreferred
              english
              romaji
              native
            }
            coverImage {
              large
              color
            }
            type
            format
            averageScore
            seasonYear
            startDate {
              year
            }
            mediaListEntry {
              status
            }
          }
          staffRole
        }
      }
    }
  }
''';
