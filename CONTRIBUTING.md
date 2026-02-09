# Contributing to Ansible AWS IAC Tutorial

First off, thank you for considering contributing to this project! This tutorial helps people learn Ansible and AWS, and your contributions make it even better.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [How Can I Contribute?](#how-can-i-contribute)
- [Development Setup](#development-setup)
- [Coding Standards](#coding-standards)
- [Pull Request Process](#pull-request-process)
- [Reporting Bugs](#reporting-bugs)
- [Suggesting Enhancements](#suggesting-enhancements)

## Code of Conduct

This project adheres to a code of conduct. By participating, you are expected to uphold this code. Please be respectful and constructive in all interactions.

## How Can I Contribute?

### Reporting Bugs

If you find a bug, please create an issue with:

- **Clear title** describing the issue
- **Detailed description** of the problem
- **Steps to reproduce** the issue
- **Expected behavior** vs actual behavior
- **Environment details** (OS, Ansible version, Python version, AWS region)
- **Error messages** or logs (if applicable)

### Suggesting Enhancements

Have an idea to make this tutorial better? Create an issue with:

- **Clear title** describing the enhancement
- **Detailed description** of the proposed feature
- **Use case** explaining why this would be helpful
- **Examples** if applicable

### Improving Documentation

Documentation improvements are always welcome:

- Fix typos or grammatical errors
- Clarify confusing sections
- Add missing information
- Improve examples
- Add troubleshooting tips

## Development Setup

### Prerequisites

1. Fork the repository
2. Clone your fork:
   ```bash
   git clone https://github.com/YOUR-USERNAME/ansible-aws-iac.git
   cd ansible-aws-iac
   ```

3. Install dependencies:
   ```bash
   make install
   # or
   pip install -r requirements.txt
   ansible-galaxy collection install amazon.aws community.aws
   ```

4. Configure AWS credentials (use a test account!)

### Testing Your Changes

#### Test Playbook Syntax

```bash
make validate
# or
ansible-playbook playbooks/provision.yml --syntax-check
```

#### Test in AWS

**Important:** Testing creates real AWS resources that may incur costs!

1. Provision infrastructure:
   ```bash
   make provision
   ```

2. Deploy application:
   ```bash
   make deploy
   ```

3. Verify everything works

4. **Always clean up:**
   ```bash
   make teardown
   ```

## Coding Standards

### Ansible Playbooks and Roles

1. **Indentation:** Use 2 spaces (not tabs)

2. **YAML Formatting:**
   ```yaml
   # Good
   - name: Create VPC
     amazon.aws.ec2_vpc_net:
       name: "{{ vpc_name }}"
       cidr_block: "{{ vpc_cidr }}"
       state: present

   # Avoid
   - name: Create VPC
     amazon.aws.ec2_vpc_net: {name: "{{ vpc_name }}", cidr_block: "{{ vpc_cidr }}", state: present}
   ```

3. **Task Names:** Always use descriptive task names
   ```yaml
   # Good
   - name: Create security group with HTTP and SSH access

   # Avoid
   - name: Create SG
   ```

4. **Variables:**
   - Use `snake_case` for variable names
   - Define defaults in `roles/*/defaults/main.yml`
   - Centralize common variables in `group_vars/all.yml`

5. **Tags:** All AWS resources should have tags
   ```yaml
   tags: "{{ common_tags | combine({'Name': resource_name}) }}"
   ```

6. **Idempotency:** All tasks should be idempotent (can run multiple times safely)

7. **Comments:** Add comments for complex logic
   ```yaml
   # Wait for targets to become healthy before proceeding
   # This ensures the application is ready to serve traffic
   - name: Wait for target group health checks
     community.aws.elb_target_info:
       target_group_arn: "{{ target_group_arn }}"
   ```

### Documentation

1. **README Updates:**
   - Keep the table of contents updated
   - Use clear, simple language
   - Include code examples
   - Test all commands before documenting

2. **Code Comments:**
   - Explain *why*, not *what*
   - Keep comments up-to-date
   - Use proper grammar and punctuation

3. **Markdown:**
   - Use proper heading hierarchy
   - Include code blocks with language specification
   - Use tables for structured data

## Pull Request Process

### Before Submitting

1. **Test your changes** thoroughly
2. **Update documentation** if needed
3. **Validate syntax:**
   ```bash
   make validate
   ```
4. **Run the complete workflow:**
   ```bash
   make all      # Provision and deploy
   make teardown # Clean up
   ```

### Submitting a Pull Request

1. **Create a new branch:**
   ```bash
   git checkout -b feature/your-feature-name
   # or
   git checkout -b fix/your-bug-fix
   ```

2. **Make your changes** following coding standards

3. **Commit with clear messages:**
   ```bash
   git commit -m "Add support for custom AMI selection"
   ```

   Good commit messages:
   - Start with a verb (Add, Fix, Update, Remove)
   - Be concise but descriptive
   - Reference issue numbers if applicable

4. **Push to your fork:**
   ```bash
   git push origin feature/your-feature-name
   ```

5. **Create Pull Request** on GitHub with:
   - Clear title
   - Description of changes
   - Related issue numbers
   - Testing performed
   - Screenshots (if UI changes)

### Pull Request Template

```markdown
## Description
Brief description of changes

## Related Issue
Fixes #123

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Documentation update
- [ ] Refactoring

## Testing Performed
- [ ] Syntax validation
- [ ] Provisioning tested in AWS
- [ ] Deployment tested
- [ ] Teardown tested
- [ ] Documentation reviewed

## Checklist
- [ ] Code follows project style
- [ ] Self-review completed
- [ ] Comments added for complex logic
- [ ] Documentation updated
- [ ] No new warnings generated
```

### Review Process

1. Maintainers will review your PR
2. Address any requested changes
3. Once approved, your PR will be merged
4. Your contribution will be acknowledged!

## Types of Contributions Needed

### High Priority

- **Cross-region testing** - Verify the tutorial works in different AWS regions
- **Error handling improvements** - Better error messages and recovery
- **Cost optimization** - Suggestions for reducing AWS costs
- **Security enhancements** - Improved security practices

### Medium Priority

- **Additional features** - HTTPS support, Auto Scaling, RDS integration
- **Alternative configurations** - Different instance types, regions, or setups
- **Monitoring and logging** - CloudWatch integration, log aggregation
- **CI/CD integration** - GitHub Actions, GitLab CI examples

### Always Welcome

- **Documentation improvements** - Clearer explanations, better examples
- **Troubleshooting tips** - Solutions to common problems
- **Tutorial enhancements** - Better learning experience
- **Bug fixes** - Any bugs you encounter

## Getting Help

- **Questions?** Open an issue with the "question" label
- **Stuck?** Check existing issues or create a new one
- **Need clarification?** Ask in your pull request

## Recognition

Contributors will be:
- Listed in the project README
- Credited in release notes
- Appreciated by the community!

## License

By contributing, you agree that your contributions will be licensed under the MIT License.

---

Thank you for contributing to make this tutorial better for everyone! 🙌
