from __future__ import annotations

FETCH_PROJECT_FIELDS = """
query($id: ID!) {
  node(id: $id) {
    ... on ProjectV2 {
      fields(first: 50) {
        nodes {
          __typename
          ... on ProjectV2Field { id databaseId name dataType isIssueField }
          ... on ProjectV2SingleSelectField {
            id
            databaseId
            name
            dataType
            isIssueField
            options { id name color description }
          }
        }
      }
    }
  }
}
"""

FETCH_PROJECT_WORKFLOWS = """
query($id: ID!, $cursor: String) {
  node(id: $id) {
    ... on ProjectV2 {
      workflows(first: 100, after: $cursor) {
        nodes { name enabled }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
"""

FETCH_PROJECT_VIEWS = """
query($id: ID!) {
  node(id: $id) {
    ... on ProjectV2 {
      url
      views(first: 100) {
        nodes {
          id
          number
          name
          layout
          filter
          configuration {
            visibleFields(first: 50) {
              nodes {
                ...ViewFieldIdentity
              }
            }
          }
          groupByFields(first: 10) {
            nodes {
              ...ViewFieldIdentity
            }
          }
          verticalGroupByFields(first: 10) {
            nodes {
              ...ViewFieldIdentity
            }
          }
          sortByFields(first: 10) {
            nodes {
              direction
              field {
                ...ViewFieldIdentity
              }
            }
          }
        }
      }
    }
  }
}
fragment ViewFieldIdentity on ProjectV2FieldCommon { id name isIssueField }
"""

CREATE_PROJECT = """
mutation($ownerId: ID!, $title: String!) {
  createProjectV2(input: {ownerId: $ownerId, title: $title}) {
    projectV2 { id title }
  }
}
"""

COPY_PROJECT = """
mutation($projectId: ID!, $ownerId: ID!, $title: String!) {
  copyProjectV2(input: {projectId: $projectId, ownerId: $ownerId, title: $title, includeDraftIssues: false}) {
    projectV2 { id title }
  }
}
"""

FETCH_REPOSITORY_ID = """
query($owner: String!, $name: String!) {
  repository(owner: $owner, name: $name) { id }
}
"""

LINK_PROJECT_TO_REPOSITORY = """
mutation($projectId: ID!, $repositoryId: ID!) {
  linkProjectV2ToRepository(input: {projectId: $projectId, repositoryId: $repositoryId}) {
    repository { id }
  }
}
"""

FETCH_PROJECT_REPOSITORY_NAMES = """
query($projectId: ID!, $cursor: String) {
  node(id: $projectId) {
    ... on ProjectV2 {
      repositories(first: 100, after: $cursor) {
        pageInfo { hasNextPage endCursor }
        nodes { nameWithOwner }
      }
    }
  }
}
"""

CREATE_SINGLE_SELECT_FIELD = """
mutation($projectId: ID!, $name: String!, $options: [ProjectV2SingleSelectFieldOptionInput!]) {
  createProjectV2Field(input: {
    projectId: $projectId,
    dataType: SINGLE_SELECT,
    name: $name,
    singleSelectOptions: $options
  }) {
    projectV2Field { ... on ProjectV2SingleSelectField { id name } }
  }
}
"""

UPDATE_SINGLE_SELECT_FIELD = """
mutation($fieldId: ID!, $options: [ProjectV2SingleSelectFieldOptionInput!]) {
  updateProjectV2Field(input: {
    fieldId: $fieldId,
    singleSelectOptions: $options
  }) {
    projectV2Field { ... on ProjectV2SingleSelectField { id name } }
  }
}
"""

CREATE_PROJECT_ISSUE_FIELD = """
mutation($projectId: ID!, $issueFieldId: ID!) {
  createProjectV2IssueField(input: {projectId: $projectId, issueFieldId: $issueFieldId}) {
    projectV2Field {
      ... on ProjectV2FieldCommon { id name isIssueField }
    }
  }
}
"""

UPDATE_PROJECT_VIEW = """
mutation($input: UpdateProjectV2ViewInput!) {
  updateProjectV2View(input: $input) {
    projectV2View { id name layout filter }
  }
}
"""

DELETE_PROJECT_VIEW = """
mutation($viewId: ID!) {
  deleteProjectV2View(input: {viewId: $viewId}) {
    projectV2View { id }
  }
}
"""

FETCH_ISSUE_ID = """
query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    issue(number: $number) { id }
  }
}
"""

FETCH_REPOSITORY_ISSUES = """
query($owner: String!, $name: String!, $cursor: String) {
  repository(owner: $owner, name: $name) {
    issues(first: 100, after: $cursor, states: [OPEN, CLOSED], orderBy: {field: CREATED_AT, direction: ASC}) {
      pageInfo { hasNextPage endCursor }
      nodes { id number }
    }
  }
}
"""

FETCH_PROJECT_ISSUE_CONTENT_IDS = """
query($projectId: ID!, $cursor: String) {
  node(id: $projectId) {
    ... on ProjectV2 {
      items(first: 100, after: $cursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          content { ... on Issue { id } }
        }
      }
    }
  }
}
"""

FETCH_PROJECT_ISSUE_ITEMS_WITH_FIELDS = """
query($projectId: ID!, $cursor: String) {
  node(id: $projectId) {
    ... on ProjectV2 {
      items(first: 100, after: $cursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          id
          content {
            ... on Issue {
              id
              number
              title
            }
          }
          fieldValues(first: 50) {
            nodes {
              __typename
              ... on ProjectV2ItemFieldSingleSelectValue {
                name
                field { ... on ProjectV2SingleSelectField { id name isIssueField } }
              }
            }
          }
        }
      }
    }
  }
}
"""

FETCH_PROJECT_ISSUE_ITEMS_WITH_ISSUE_FIELDS = """
query($projectId: ID!, $cursor: String) {
  node(id: $projectId) {
    ... on ProjectV2 {
      items(first: 100, after: $cursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          id
          content {
            ... on Issue {
              id
              number
              title
              repository { nameWithOwner }
              issueFieldValues(first: 100) {
                nodes {
                  __typename
                  ... on IssueFieldSingleSelectValue {
                    name
                    field { ... on IssueFieldSingleSelect { name } }
                  }
                  ... on IssueFieldDateValue {
                    value
                    field { ... on IssueFieldDate { name } }
                  }
                }
              }
            }
          }
          fieldValues(first: 50) {
            nodes {
              __typename
              ... on ProjectV2ItemFieldSingleSelectValue {
                name
                field { ... on ProjectV2SingleSelectField { id name isIssueField } }
              }
            }
          }
        }
      }
    }
  }
}
"""

FIND_PROJECT_ITEM_ID = """
query($projectId: ID!) {
  node(id: $projectId) {
    ... on ProjectV2 {
      items(first: 100) {
        nodes {
          id
          content { ... on Issue { id } }
        }
      }
    }
  }
}
"""

VERIFY_ITEM_FIELDS = """
query($itemId: ID!) {
  node(id: $itemId) {
    ... on ProjectV2Item {
      id
      project { id }
      content { ... on Issue { id } }
      fieldValues(first: 100) {
        pageInfo { hasNextPage }
        nodes {
          ... on ProjectV2ItemFieldSingleSelectValue {
            name
            optionId
            field { ... on ProjectV2SingleSelectField { id name isIssueField } }
          }
        }
      }
    }
  }
}
"""

FIND_PROJECT_ITEM_WITH_FIELDS = """
query($projectId: ID!) {
  node(id: $projectId) {
    ... on ProjectV2 {
      items(first: 100) {
        nodes {
          id
          content { ... on Issue { id } }
          fieldValues(first: 50) {
            nodes {
              __typename
              ... on ProjectV2ItemFieldSingleSelectValue {
                name
                field { ... on ProjectV2SingleSelectField { id name isIssueField } }
              }
            }
          }
        }
      }
    }
  }
}
"""

ADD_PROJECT_ITEM = """
mutation($projectId: ID!, $contentId: ID!) {
  addProjectV2ItemById(input: {projectId: $projectId, contentId: $contentId}) {
    item { id }
  }
}
"""

UPDATE_ITEM_FIELD = """
mutation($projectId: ID!, $itemId: ID!, $fieldId: ID!, $optionId: String!) {
  updateProjectV2ItemFieldValue(input: {
    projectId: $projectId,
    itemId: $itemId,
    fieldId: $fieldId,
    value: {singleSelectOptionId: $optionId}
  }) {
    projectV2Item { id }
  }
}
"""
